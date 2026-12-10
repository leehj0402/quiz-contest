// 공통 머리. 로그인한 화면에는 logout 단추를 둔다(공고 2.6.2항).
import Link from 'next/link';
import { getViewer } from '@/lib/viewer';
import { signOut } from '@/lib/actions/auth';

export default async function Header() {
  const { user, profile, ready } = await getViewer();

  if (!ready) {
    return (
      <header className="site-head">
        <Link href="/" className="brand">
          퀴즈 대회
        </Link>
      </header>
    );
  }

  return (
    <header className="site-head">
      <Link href="/" className="brand">
        퀴즈 대회
      </Link>

      <div className="head-right">
        {user ? (
          <>
            <span className="who">
              {profile ? `${profile.display_name} (${profile.role === 'setter' ? '출제자' : '응시자'})` : '역할 미정'}
            </span>
            <form action={signOut}>
              <button data-testid="logout" type="submit">
                로그아웃
              </button>
            </form>
          </>
        ) : (
          <Link href="/login">로그인</Link>
        )}
      </div>
    </header>
  );
}
