// /api/vision — OpenAI Vision proxy (얼굴 묘사)
export const config = { runtime: 'nodejs', maxDuration: 60 };

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });
  const { image } = req.body || {};
  if (!image) return res.status(400).json({ error: 'image (base64) required' });

  const apiKey = process.env.OPENAI_API_KEY;
  if (!apiKey || !apiKey.startsWith('sk-')) {
    return res.status(500).json({ error: 'OPENAI_API_KEY missing or invalid' });
  }

  const model = process.env.OPENAI_VISION_MODEL || 'gpt-4o-mini';
  const promptText = "Describe ONLY the FACE of this person for a Joseon dynasty portrait painter. Output a comma-separated list of facial attributes in English ONLY. NEVER describe: hands, body, clothes, accessories, glasses, background, lighting. ONLY describe: gender, approximate age range, face shape, skin tone, hair (color/hairline only), eyebrows (thick/thin, shape), eyes (size, shape, monolid/double), nose (bridge, tip, nostril), mouth (size, lip thickness, corner), distinctive marks, jaw line. Be specific but neutral. No glasses, no headwear.";

  try {
    const r = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model,
        max_tokens: 600,
        messages: [{
          role: 'user',
          content: [
            { type: 'text', text: promptText },
            { type: 'image_url', image_url: { url: `data:image/jpeg;base64,${image}` } }
          ]
        }]
      })
    });
    const text = await r.text();
    if (!r.ok) return res.status(r.status).json({ error: 'OpenAI: ' + text });
    const j = JSON.parse(text);
    return res.status(200).json({ description: j.choices[0].message.content });
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
}
