// 첫 화면. 공고 2.6.1항이 요구하는 것:
//  - 로그인 칸 (login-email, login-password, login-submit, login-github)  → P3에서 넣는다
//  - 대회 목록, 대회마다 contest-link                                      → P4에서 넣는다
//  - 출제자에게 contest-new                                                → P4에서 넣는다
// 지금은 배포가 되는지와 build-sha·submitter가 보이는지만 확인하는 뼈대다.

export default function Home() {
  return (
    <main>
      <h1>퀴즈 대회</h1>
      <p>준비 중입니다.</p>
    </main>
  );
}
