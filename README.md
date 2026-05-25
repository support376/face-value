# 觀相 · Face Value

조선 명리학 기반 AI 관상 분석 웹 앱.

## 구조

```
관상/
├── app.html                 메인 앱 (인트로 → 입력 → 카메라 → 분석 → 결과)
├── claude-prompt.txt        Claude 분석 프롬프트 템플릿
├── assets/                  포스터·도해 이미지
├── api/                     Vercel Serverless Functions
│   ├── vision.js              OpenAI Vision (얼굴 묘사)
│   ├── twin-instantid.js      Replicate InstantID (placeholder 모드)
│   ├── analyze.js             Anthropic Claude (관상 풀이)
│   └── health.js              환경변수 체크
├── vercel.json              Vercel 배포 설정
├── package.json             Node.js 메타
├── .env.example            환경변수 템플릿
│
├── server.ps1              로컬 PowerShell 서버 (테스트용, 배포 X)
├── start.bat               로컬 실행 (Windows)
└── face-test.html          초기 디버그 페이지 (배포 X)
```

## 기술 스택

- **얼굴 측정**: MediaPipe FaceLandmarker (브라우저, 478 랜드마크)
- **얼굴 묘사**: OpenAI Vision (`gpt-4o-mini`)
- **디지털 트윈**: Replicate InstantID (`zsxkib/instant-id`, 현재 placeholder)
- **관상 해석**: Anthropic Claude (`claude-sonnet-4-5`)
- **배포**: Vercel (Node.js 18+ serverless)

## 로컬 실행 (Windows, PowerShell 서버)

1. `.env.example` 복사 → `.env`로 이름 변경 → API 키 입력
2. `start.bat` 더블클릭
3. 자동으로 `http://localhost:8765` 열림

## Vercel 배포

1. GitHub repo 푸시 (아래 Git 섹션)
2. https://vercel.com 접속 → Import GitHub repo
3. Environment Variables 추가:
   - `OPENAI_API_KEY`
   - `ANTHROPIC_API_KEY`
   - `REPLICATE_API_TOKEN` (선택)
   - `REPLICATE_INSTANTID_VERSION` (선택)
   - `ENABLE_INSTANTID=true` (디지털 트윈 켜려면)
4. Deploy 클릭 → 자동 빌드

## Git 첫 푸시

```bash
cd "C:\Users\leein\Documents\Claude\Projects\관상"
git init
git add .
git status   # .env가 빠졌는지 확인 필수
git commit -m "Initial commit: 觀相 v2"
git branch -M main
git remote add origin https://github.com/support376/face-value.git
git push -u origin main
```

## 보안

- `.env`는 절대 git에 커밋하지 말 것 (`.gitignore`에 등록됨)
- API 키 노출 시 즉시 무효화 후 재발급

## 라이선스

내부 프로토타입 (private)
