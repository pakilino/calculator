// Start with the lighter free-tier model, then retain the existing models as fallbacks.
const MODEL_AUTO = ['gemini-3.1-flash-lite', 'gemini-3.8-flash', 'gemini-3.5-flash-lite'];
const ALLOWED_MODELS = new Set(MODEL_AUTO);
const WINDOW_MS = 5 * 60 * 1000;
const MAX_REQUESTS_PER_WINDOW = 15;
const MAX_IMAGE_BASE64_CHARS = 3_500_000;
const MAX_UPSTREAM_REQUEST_MS = 9_000;
const TOTAL_UPSTREAM_BUDGET_MS = 22_000;
const MAX_ATTEMPTS_PER_MODEL = 1;
const rateBuckets = new Map();

function sendError(res, status, message) {
  return res.status(status).json({ error: message });
}

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

module.exports = async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') return res.status(204).end();
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST, OPTIONS');
    return sendError(res, 405, 'Method not allowed.');
  }

  const ip = String(req.headers['x-forwarded-for'] || req.socket?.remoteAddress || 'unknown')
    .split(',')[0].trim();
  const now = Date.now();
  const bucket = rateBuckets.get(ip);
  if (!bucket || now - bucket.startedAt >= WINDOW_MS) {
    rateBuckets.set(ip, { startedAt: now, count: 1 });
  } else {
    bucket.count += 1;
    if (bucket.count > MAX_REQUESTS_PER_WINDOW) {
      return sendError(res, 429, 'Too many requests. Please wait a few minutes and try again.');
    }
  }

  const apiKey = process.env.GEMINI_API_KEY;
  if (!apiKey) {
    return sendError(res, 503, 'The AI service is being configured. Please try again later.');
  }

  const body = req.body && typeof req.body === 'object' ? req.body : {};
  const prompt = typeof body.prompt === 'string' ? body.prompt.trim() : '';
  const currentExpression = typeof body.currentExpression === 'string' ? body.currentExpression.slice(0, 2000) : '';
  const currentResult = typeof body.currentResult === 'string' ? body.currentResult.slice(0, 200) : '';
  const angleUnit = ['deg', 'rad', 'grad'].includes(body.angleUnit) ? body.angleUnit : 'deg';
  const imageBase64 = typeof body.imageBase64 === 'string' ? body.imageBase64 : '';
  const imageMimeType = ['image/jpeg', 'image/png', 'image/webp'].includes(body.imageMimeType)
    ? body.imageMimeType
    : 'image/jpeg';
  const requestedModel = typeof body.aiModel === 'string' ? body.aiModel : 'auto';
  const modelMode = requestedModel === 'auto' ? 'auto'
    : ALLOWED_MODELS.has(requestedModel) ? requestedModel : 'auto';
  const modelsToTry = modelMode === 'auto' ? MODEL_AUTO : [modelMode];

  if (!prompt && !imageBase64) return sendError(res, 400, 'Enter a question or attach an image.');
  if (prompt.length > 10000) return sendError(res, 413, 'The question is too long.');
  if (imageBase64.length > MAX_IMAGE_BASE64_CHARS) {
    return sendError(res, 413, 'The image is too large. Please choose a smaller image.');
  }

  const supportedSyntax = [
    'Operators: +, -, *, /, ^, mod, !, % (postfix divide by 100).',
    'Constants: pi, e, phi, Ans.',
    'Functions: sin, cos, tan, csc, sec, cot, asin, acos, atan, sinh, cosh,',
    'tanh, asinh, acosh, atanh, ln, log (base 10), log2, logBase(b, x),',
    'exp, sqrt, cbrt, root(n, x), abs, floor, ceil, round, nCr, nPr, gcd, lcm.'
  ].join('\\n');

  const instructions = `
You are SciVision AI, a careful educational mathematics, science, and general-subject tutor inside a scientific calculator.

Read the student's question carefully. If an image is supplied, transcribe the visible question faithfully before answering. Solve it accurately and explain the reasoning in concise numbered steps suitable for a student. Avoid unnecessary repetition. For mathematics and science, show the working, formulas, units, and relevant assumptions. If the image is blurry or information is missing, say exactly what needs clarification; never invent missing details.

The calculator's executable expression syntax is limited to:
${supportedSyntax}
Current angle mode: ${angleUnit.toUpperCase()}.

Return only a valid JSON object with these keys:
{
  "summary": "Concise final answer or explanation",
  "executable_expression": "A valid expression using only the supported calculator syntax, or null if no numeric expression applies",
  "steps": ["Step 1", "Step 2"],
  "answer_note": "Units, assumptions, or other important note, or null"
}
Only provide executable_expression when it is a complete, safe-to-evaluate expression that represents the numeric calculation. Do not put symbolic variables into it.
`;

  const userText = `
Calculator context:
- Current expression: ${currentExpression || 'none'}
- Current display result: ${currentResult || 'none'}
- Angle mode: ${angleUnit.toUpperCase()}

Student request: ${prompt}
`;

  const parts = [{ text: instructions + '\\n' + userText }];
  if (imageBase64) {
    parts.push({ inlineData: { mimeType: imageMimeType, data: imageBase64 } });
  }

  try {
    let upstream = null;
    let result = {};
    let selectedModel = null;
    let lastStatus = 0;
    const upstreamDeadline = Date.now() + TOTAL_UPSTREAM_BUDGET_MS;

    // Keep provider attempts short and move to the backup model quickly when the first model is slow or unavailable.
    for (const model of modelsToTry) {
      for (let attempt = 0;
        attempt < MAX_ATTEMPTS_PER_MODEL && Date.now() < upstreamDeadline;
        attempt += 1) {
        upstream = null;
        const remainingMs = upstreamDeadline - Date.now();
        const controller = new AbortController();
        const requestTimer = setTimeout(
          () => controller.abort(),
          Math.min(MAX_UPSTREAM_REQUEST_MS, remainingMs)
        );

        try {
          upstream = await fetch(
            `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
            {
              method: 'POST',
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey
              },
              body: JSON.stringify({
                contents: [{ role: 'user', parts }],
                generationConfig: {
                  responseMimeType: 'application/json',
                  maxOutputTokens: 1200
                }
              }),
              signal: controller.signal
            }
          );

          result = await upstream.json().catch(() => ({}));
          if (upstream.ok) {
            selectedModel = model;
            break;
          }
          lastStatus = upstream.status;
        } catch (requestError) {
          result = {};
          lastStatus = 0;
          console.warn('Gemini upstream request interrupted:', {
            model,
            attempt: attempt + 1,
            reason: requestError?.name || 'NetworkError'
          });
        } finally {
          clearTimeout(requestTimer);
        }

        if (selectedModel) break;

        const retryable = !upstream || [429, 500, 502, 503, 504].includes(upstream.status);
        if (!retryable || attempt === MAX_ATTEMPTS_PER_MODEL - 1) break;

        const retryAfterHeader = upstream?.headers?.get('retry-after');
        const retryAfterSeconds = Number(retryAfterHeader);
        const retryAfterDate = retryAfterHeader && Number.isNaN(retryAfterSeconds)
          ? Date.parse(retryAfterHeader)
          : NaN;
        const retryAfterMs = Number.isFinite(retryAfterSeconds) && retryAfterSeconds > 0
          ? retryAfterSeconds * 1000
          : Number.isFinite(retryAfterDate)
            ? Math.max(0, retryAfterDate - Date.now())
            : 0;
        const backoffMs = 0;
        const remainingAfterRequest = upstreamDeadline - Date.now();
        if (remainingAfterRequest <= 0) break;
        if (retryAfterMs > 0) await wait(Math.min(retryAfterMs, 500, remainingAfterRequest));
      }
      if (selectedModel) break;
    }

    if (!selectedModel) {
      const providerMessage = typeof result.error?.message === 'string'
        ? result.error.message.slice(0, 300)
        : 'No provider error message was supplied.';
      console.error('Gemini models unavailable:', {
        mode: modelMode,
        triedModels: modelsToTry,
        status: lastStatus,
        providerMessage
      });
      return sendError(res, 502, lastStatus === 503 || lastStatus === 429
        ? 'Gemini is busy right now. Auto mode tried the available free models; please try again shortly.'
        : 'The AI provider is temporarily unavailable. Please try again shortly.');
    }

    const output = result.candidates?.[0]?.content?.parts
      ?.filter((part) => typeof part.text === 'string')
      .map((part) => part.text)
      .join('\\n')
      .trim();

    if (!output) return sendError(res, 502, 'The AI provider returned an empty answer. Please try again.');

    let parsed;
    try {
      parsed = JSON.parse(output);
    } catch {
      return sendError(res, 502, 'The AI provider returned an unexpected answer format. Please try again.');
    }

    return res.status(200).json({
      summary: typeof parsed.summary === 'string' ? parsed.summary : '',
      executable_expression: typeof parsed.executable_expression === 'string'
        ? parsed.executable_expression : null,
      steps: Array.isArray(parsed.steps) ? parsed.steps.map(String) : [],
      answer_note: typeof parsed.answer_note === 'string' ? parsed.answer_note : null,
      model_used: selectedModel
    });
  } catch (error) {
    console.error('Gemini proxy error:', error?.message || 'Unknown error');
    return sendError(res, 502, 'Could not reach the AI provider. Please try again.');
  }
};
