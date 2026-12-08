// 공고 2.6.9항: build-sha 와 submitter 는 로그인하지 않은 첫 화면에도 보여야 한다(R66, R67).
// 그래서 레이아웃에 두어 모든 화면에 그려지게 한다.

export default function Footer() {
  // 값: NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA (Vercel이 자동으로 넣는다)
  // 로컬에서는 비어 있으므로 'dev'로 표시한다. 채점은 배포 앱으로 한다.
  const sha = process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA;
  const buildSha = sha ? sha.slice(0, 7) : 'dev';

  // 예: 「3017 홍길동」. 실제 값은 .env 와 Vercel 환경 변수에 둔다.
  const submitter = process.env.NEXT_PUBLIC_SUBMITTER || '0000 이름';

  return (
    <footer>
      <span data-testid="build-sha">{buildSha}</span>
      <span data-testid="submitter">{submitter}</span>
    </footer>
  );
}
