const MODELS = ['gemini-3.1-flash-lite', 'gemini-3.5-flash'];
const WINDOW_MS = 5 * 60 * 1000;
const MAX_REQUESTS_PER_WINDOW = 15;
const MAX_PROMPT_CHARS = 50000;
const MAX_UPSTREAM_REQUEST_MS = 25000;
const TOTAL_UPSTREAM_BUDGET_MS = 55000;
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
    return sendError(res, 503, 'The AI service is not configured. Please try again later.');
  }

  const body = req.body && typeof req.body === 'object' ? req.body : {};
  const prompt = typeof body.prompt === 'string' ? body.prompt.trim() : '';
  if (!prompt) return sendError(res, 400, 'Enter a message.');
  if (prompt.length > MAX_PROMPT_CHARS) {
    return sendError(res, 413, 'The conversation is too long. Please start a new chat.');
  }

  const deadline = Date.now() + TOTAL_UPSTREAM_BUDGET_MS;
  let lastStatus = 0;
  let lastError = '';

  for (const model of MODELS) {
    for (let attempt = 0;
      attempt < MAX_ATTEMPTS_PER_MODEL && Date.now() < deadline;
      attempt += 1) {
      const remaining = deadline - Date.now();
      if (remaining <= 1000) break;

      const controller = new AbortController();
      const timeoutMs = Math.min(MAX_UPSTREAM_REQUEST_MS, remaining);
      const timer = setTimeout(() => controller.abort(), timeoutMs);

      try {
        const upstream = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey
            },
            body: JSON.stringify({
              systemInstruction: {
                parts: [{
                  text: 'You are EDITEK AI, developed by EDITEK SOLUTIONS. Your name is EDITEK AI and your developer is EDITEK SOLUTIONS. If the user directly asks who you are or who developed you, say: "I am EDITEK AI, developed by EDITEK SOLUTIONS." Do not add this introduction to unrelated answers. Only greet the user when the user actually greets you. You are a text-only assistant in this application. You cannot generate or attach images, run tools, call DALL-E, or execute external actions. Never invent tool calls or output action objects, JSON command blocks, function-call syntax, or internal thoughts. In particular, never output fields such as action, action_input, or thought. If asked to draw or generate an image, politely explain that image generation is not currently available in this app and offer a useful text description instead. Respond only with clear, natural language that directly addresses the latest user request. Do not claim to be made by Google, Gemini, OpenAI, or another developer; Gemini is only the underlying AI technology.'
                }]
              },
              contents: [{ role: 'user', parts: [{ text: prompt }] }],
              generationConfig: { maxOutputTokens: 1200, temperature: 0.7 }
            }),
            signal: controller.signal
          }
        );

        const data = await upstream.json().catch(() => ({}));
        if (!upstream.ok) {
          lastStatus = upstream.status;
          lastError = typeof data.error?.message === 'string'
            ? data.error.message.slice(0, 250)
            : 'No provider error message was supplied.';
          console.warn('EDITEK Gemini provider returned an error:', {
            model, attempt: attempt + 1, status: lastStatus, message: lastError
          });

          const retryable = [429, 500, 502, 503, 504].includes(upstream.status);
          if (!retryable || attempt === MAX_ATTEMPTS_PER_MODEL - 1) break;

          const retryAfter = Number(upstream.headers.get('retry-after'));
          const delay = Number.isFinite(retryAfter) && retryAfter > 0
            ? Math.min(retryAfter * 1000, 2000)
            : 750 * (2 ** attempt);
          const remainingAfterResponse = deadline - Date.now();
          if (remainingAfterResponse <= delay + 500) break;
          await wait(delay);
          continue;
        }

        const reply = data.candidates?.[0]?.content?.parts
          ?.filter((part) => typeof part.text === 'string')
          .map((part) => part.text)
          .join('\\n')
          .trim();

        if (!reply) {
          lastStatus = 502;
          lastError = data.promptFeedback?.blockReason
            ? `Prompt blocked: ${data.promptFeedback.blockReason}`
            : 'The model returned no text.';
          console.warn('EDITEK Gemini returned no text:', { model, reason: lastError });
          break;
        }

        return res.status(200).json({
          summary: reply,
          steps: [],
          answer_note: null,
          model_used: model
        });
      } catch (error) {
        lastStatus = 0;
        lastError = error?.name === 'AbortError' ? 'Request timed out' : 'Network request failed';
        console.warn('EDITEK Gemini request interrupted:', {
          model, attempt: attempt + 1, reason: lastError
        });
        if (attempt === MAX_ATTEMPTS_PER_MODEL - 1) break;
      } finally {
        clearTimeout(timer);
      }
    }
  }

  console.error('EDITEK Gemini models unavailable:', { status: lastStatus, reason: lastError });
  return sendError(res, 502, 'The AI provider is temporarily unavailable. Please try again shortly.');
};
