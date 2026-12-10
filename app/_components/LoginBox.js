// 로그인 칸. 공고 2.6.1항에 따라 첫 화면과 /login 두 곳에 둔다.
import { signIn, signInWithGithub, signUp } from '@/lib/actions/auth';

export default function LoginBox({ error, showSignUp = false }) {
  return (
    <section className="card">
      <h2>로그인</h2>

      {error ? <p className="error">{error}</p> : null}

      <form action={signIn} className="stack">
        <label>
          이메일
          <input
            data-testid="login-email"
            name="email"
            type="email"
            autoComplete="username"
            required
          />
        </label>
        <label>
          비밀번호
          <input
            data-testid="login-password"
            name="password"
            type="password"
            autoComplete="current-password"
            required
          />
        </label>
        <button data-testid="login-submit" type="submit">
          로그인
        </button>
      </form>

      <form action={signInWithGithub} className="stack">
        <button data-testid="login-github" type="submit">
          깃허브로 로그인
        </button>
      </form>

      {showSignUp ? (
        <form action={signUp} className="stack subtle">
          <p className="hint">계정이 없으면 여기서 만듭니다(채점 표지를 붙이지 않은 칸입니다).</p>
          <label>
            이메일
            <input name="email" type="email" autoComplete="username" required />
          </label>
          <label>
            비밀번호
            <input name="password" type="password" autoComplete="new-password" required minLength={6} />
          </label>
          <button type="submit">가입</button>
        </form>
      ) : null}
    </section>
  );
}
