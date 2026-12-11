const MODELS = ['gemini-3.1-flash-lite', 'gemini-3.5-flash'];
const WINDOW_MS = 5 * 60 * 1000;
const MAX_REQUESTS_PER_WINDOW = 15;
const MAX_PROMPT_CHARS = 50000;
const MAX_UPSTREAM_REQUEST_MS = 45000;
const TOTAL_UPSTREAM_BUDGET_MS = 58000;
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

  // Route explicit drawing/image requests to Gemini's image-generation model.
  const wantsImage = /\b(draw|generate|create|make|illustrate|paint)\b/i.test(prompt)
    && !/\b(how to draw|how do i draw|how can i draw|steps to draw)\b/i.test(prompt);
  if (wantsImage) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 52000);
    try {
      const upstream = await fetch(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-image:generateContent',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey
          },
          body: JSON.stringify({
            contents: [{ role: 'user', parts: [{ text: prompt }] }],
            generationConfig: {
              responseModalities: ['TEXT', 'IMAGE'],
              imageConfig: { aspectRatio: '1:1', imageSize: '1K' }
            }
          }),
          signal: controller.signal
        }
      );
      const data = await upstream.json().catch(() => ({}));
      if (!upstream.ok) {
        console.warn('EDITEK image generation failed:', {
          status: upstream.status,
          reason: String(data.error?.message || 'No provider message').slice(0, 220)
        });
        if (upstream.status === 429) {
          return sendError(res, 429, 'Image generation has reached its current Google AI usage limit. Text chat is still available; please try image generation again after the limit resets.');
        }
        if (upstream.status === 403) {
          return sendError(res, 503, 'Google AI has not currently authorized image generation for this service. Text chat is still available.');
        }
        return sendError(res, 502, 'Image generation is temporarily unavailable. Please try again later.');
      }
      const parts = data.candidates?.[0]?.content?.parts || [];
      const imagePart = parts.find((part) =>
        typeof part.inlineData?.data === 'string' &&
        typeof part.inlineData?.mimeType === 'string'
      );
      const imageText = parts.filter((part) => typeof part.text === 'string')
        .map((part) => part.text).join('\n').trim();
      if (!imagePart) {
        console.warn('EDITEK image model returned no image:', {
          finishReason: data.candidates?.[0]?.finishReason || 'unknown',
          promptFeedback: data.promptFeedback?.blockReason || null
        });
        return sendError(res, 502, 'The image could not be generated. Please try a different description.');
      }
      return res.status(200).json({
        summary: imageText || 'Here is the image you requested.',
        imageBase64: imagePart.inlineData.data,
        mimeType: imagePart.inlineData.mimeType,
        model_used: 'gemini-3.1-flash-image'
      });
    } catch (error) {
      console.warn('EDITEK image request interrupted:', error?.name || 'Error');
      return sendError(res, 502, 'Image creation took too long or the service was unavailable. Please try again.');
    } finally {
      clearTimeout(timer);
    }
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
                  text: 'You are EDITEK AI, developed by EDITEK SOLUTIONS. If asked who you are or who developed you, identify yourself that way. Be helpful, accurate, clear, and natural. Answer the user directly in ordinary conversational language. Do not output source code, programming examples, raw markup, debugging text, stack traces, or technical implementation details unless the user explicitly asks for programming or technical help. Do not include web links or URLs unless the user asks for a link or a link is genuinely necessary to answer the request. Never invent links. Do not expose internal server errors, provider errors, API details, credentials, or diagnostics; if a service is unavailable, explain briefly in plain language. Do not claim to create or attach an image or other file unless it was actually generated and returned. Gemini is the underlying AI technology; EDITEK AI is the assistant product.'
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
          .join('\n')
          .trim();

        if (!reply) {
          lastStatus = 502;
          lastError = data.promptFeedback?.blockReason
            ? `Prompt blocked: ${data.promptFeedback.blockReason}`
            : 'The model returned no text.';
          console.warn('EDITEK Gemini returned no text:', { model, reason: lastError });
          break;
        }

        // Never expose model-generated tool/action payloads as chat messages.
        const looksLikeToolPayload =
          /"action"\s*:\s*"[^"]+\.[^"]+"/i.test(reply) ||
          /"action_input"\s*:/i.test(reply) ||
          /<\|?(?:tool_call|function_call)\|?>/i.test(reply);
        const safeReply = looksLikeToolPayload
          ? 'I can help describe the image you want, but image creation is not available in this version yet.'
          : reply;

        return res.status(200).json({
          summary: safeReply,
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
