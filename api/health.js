// /api/health — 환경변수 체크
export const config = { runtime: 'nodejs' };

export default function handler(req, res) {
  const k = (v, prefix) => !!(v && v.startsWith(prefix) && v.length > 20);
  res.status(200).json({
    ok: true,
    openai: k(process.env.OPENAI_API_KEY, 'sk-'),
    anthropic: k(process.env.ANTHROPIC_API_KEY, 'sk-ant'),
    replicate: k(process.env.REPLICATE_API_TOKEN, 'r8_'),
    instantid_enabled: process.env.ENABLE_INSTANTID === 'true',
    runtime: 'vercel-node',
  });
}
