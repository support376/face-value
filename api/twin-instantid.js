// /api/twin-instantid — Replicate InstantID proxy
// 현재 placeholder 모드. 호출되면 placeholder 응답 즉시 반환.
// 실제 InstantID 호출은 ENABLE_INSTANTID=true 환경변수로 활성화.
export const config = { runtime: 'nodejs', maxDuration: 120 };

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });

  // v2: 디지털 트윈 일시 중단. placeholder 응답
  if (process.env.ENABLE_INSTANTID !== 'true') {
    await new Promise(r => setTimeout(r, 1500));
    return res.status(200).json({ image_url: null, placeholder: true });
  }

  const { image } = req.body || {};
  if (!image) return res.status(400).json({ error: 'image required' });

  const apiKey = process.env.REPLICATE_API_TOKEN;
  const version = process.env.REPLICATE_INSTANTID_VERSION;
  if (!apiKey || !version) {
    return res.status(500).json({ error: 'REPLICATE token/version missing' });
  }

  const prompt = "Traditional Korean Joseon dynasty portrait painting (mukhwa style), wearing traditional hanbok and black gat hat, hand-painted ink and light color on rice paper, classical East Asian portraiture of 17-19th century Korea, headshot only, centered, facing forward, calm dignified expression, visible brushstrokes, ink wash, off-white aged paper background, NO body below shoulders, NO hands, NO text, NO chinese characters, NO signature, highly detailed realistic face within painted style";
  const negPrompt = "lowres, bad anatomy, text, signature, watermark, modern clothes, sunglasses, multiple people, body, hands, full body";

  try {
    // Create prediction
    const createResp = await fetch('https://api.replicate.com/v1/predictions', {
      method: 'POST',
      headers: {
        'Authorization': `Token ${apiKey}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        version,
        input: {
          image: `data:image/jpeg;base64,${image}`,
          prompt,
          negative_prompt: negPrompt,
          num_inference_steps: 30,
          guidance_scale: 5,
          ip_adapter_scale: 0.8,
          controlnet_conditioning_scale: 0.8
        }
      })
    });
    const createText = await createResp.text();
    if (!createResp.ok) return res.status(createResp.status).json({ error: 'Replicate create: ' + createText });
    const pred = JSON.parse(createText);

    // Poll
    let outputUrl = null;
    let predId = pred.id;
    if (pred.output) {
      outputUrl = Array.isArray(pred.output) ? pred.output[0] : pred.output;
    }
    if (!outputUrl) {
      for (let i = 0; i < 45; i++) {
        await new Promise(r => setTimeout(r, 2000));
        const statusResp = await fetch(`https://api.replicate.com/v1/predictions/${predId}`, {
          headers: { 'Authorization': `Token ${apiKey}` }
        });
        const status = await statusResp.json();
        if (status.status === 'succeeded') {
          outputUrl = Array.isArray(status.output) ? status.output[0] : status.output;
          break;
        } else if (status.status === 'failed' || status.status === 'canceled') {
          return res.status(500).json({ error: 'Replicate: ' + (status.error || 'failed') });
        }
      }
    }

    if (!outputUrl) return res.status(504).json({ error: 'Replicate timeout' });
    return res.status(200).json({ image_url: outputUrl });
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
}
