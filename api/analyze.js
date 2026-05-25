// /api/analyze — Anthropic Claude proxy (관상 풀이)
import fs from 'fs';
import path from 'path';

export const config = { runtime: 'nodejs', maxDuration: 90 };

let cachedPrompt = null;
function loadPrompt() {
  if (cachedPrompt) return cachedPrompt;
  // Try multiple paths (Vercel deploys differently)
  const candidates = [
    path.join(process.cwd(), 'claude-prompt.txt'),
    path.join(process.cwd(), 'api', 'claude-prompt.txt'),
  ];
  for (const p of candidates) {
    try {
      cachedPrompt = fs.readFileSync(p, 'utf-8');
      return cachedPrompt;
    } catch {}
  }
  throw new Error('claude-prompt.txt not found');
}

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });
  const { measurements, saju, user, faceDescription } = req.body || {};
  if (!user) return res.status(400).json({ error: 'user info required' });

  const apiKey = process.env.ANTHROPIC_API_KEY;
  if (!apiKey || !apiKey.startsWith('sk-ant')) {
    return res.status(500).json({ error: 'ANTHROPIC_API_KEY missing or invalid' });
  }
  const model = process.env.ANTHROPIC_MODEL || 'claude-sonnet-4-5';

  let template;
  try {
    template = loadPrompt();
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }

  const prompt = template
    .replace(/\{NAME\}/g, user.name || '익명')
    .replace(/\{GENDER\}/g, user.gender || '')
    .replace(/\{BIRTH\}/g, user.birth || '')
    .replace(/\{TIME\}/g, user.time || '')
    .replace(/\{ZODIAC\}/g, user.zodiac || '')
    .replace(/\{STAR\}/g, user.star || '')
    .replace(/\{FACE_DESC\}/g, faceDescription || '')
    .replace(/\{MEASUREMENTS\}/g, measurements || '')
    .replace(/\{SAJU\}/g, saju || '');

  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model,
        max_tokens: 3000,
        messages: [{ role: 'user', content: prompt }]
      })
    });
    const text = await r.text();
    if (!r.ok) return res.status(r.status).json({ error: 'Anthropic: ' + text });
    const j = JSON.parse(text);
    return res.status(200).json({ analysis: j.content[0].text });
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
}
