// 공고 2.6.9항: build-sha 와 submitter 는 로그인하지 않은 첫 화면에도 보여야 한다(R66, R67).
// 그래서 레이아웃에 두어 모든 화면 아래에 그려지게 한다.

export default function Footer() {
  // 값: NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA (Vercel이 자동으로 넣는다) 앞 7자리.
  // 로컬에서는 비어 있으므로 'local'로 표시한다. 채점은 배포 앱으로 한다.
  const sha = process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA;
  const buildSha = sha ? sha.slice(0, 7) : 'local';

  // 공고 2.6.9항의 예: 「3017 홍길동」. 제출자 자신의 학번·이름은 공고 3.2절 4번의 예외다.
  // 환경 변수가 없어도 표지가 비지 않도록 기본값에 실제 값을 둔다.
  const submitter = process.env.NEXT_PUBLIC_SUBMITTER || '1970 이현지';

  return (
    <footer>
      <span data-testid="build-sha">{buildSha}</span>
      <span data-testid="submitter">{submitter}</span>
    </footer>
  );
}
