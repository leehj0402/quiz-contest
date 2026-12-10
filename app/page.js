// 화면 1: 첫 화면. 공고 2.6.1항이 요구하는 것:
//  - 로그인 칸 (login-email, login-password, login-submit, login-github)
//  - 대회 목록, 대회마다 contest-link
//  - 출제자에게 contest-new (개최 칸은 /contests/new에 있으므로 링크로 둔다)
// 외부인도 이 목록에서 대회 화면을 거쳐 순위표로 갈 수 있어야 한다(R3, R44).
import Link from 'next/link';
import { redirect } from 'next/navigation';
import LoginBox from '@/app/_components/LoginBox';
import { getViewer } from '@/lib/viewer';
import { kst } from '@/lib/time';

export const dynamic = 'force-dynamic';

export default async function Home() {
  const { supabase, user, profile, ready } = await getViewer();

  // 환경 변수가 없으면 Supabase를 부르지 않고 알린다.
  //   까닭: 여기서 죽으면 공통 바닥의 build-sha·submitter 까지 사라진다(R66, R67).
  if (!ready) {
    return (
      <main>
        <h1>퀴즈 대회</h1>
        <p className="error">
          서버에 Supabase 환경 변수(NEXT_PUBLIC_SUPABASE_URL,
          NEXT_PUBLIC_SUPABASE_ANON_KEY)가 설정되지 않았습니다.
        </p>
      </main>
    );
  }

  // 첫 로그인 뒤 역할이 없으면 역할 선택 화면으로 보낸다.
  if (user && !profile) redirect('/role');

  // qz_contests 는 「누구나 select」 정책이다(DESIGN 3.2절). 비밀이 없는 표다.
  const { data: contests, error } = await supabase
    .from('qz_contests')
    .select('id, title, starts_at, ends_at')
    .order('starts_at', { ascending: false });

  return (
    <main>
      <h1>퀴즈 대회</h1>

      {user ? null : (
        <p className="hint">로그인하지 않아도 대회 목록과 순위표를 볼 수 있습니다.</p>
      )}

      <section>
        <div className="row between">
          <h2>대회 목록</h2>
          {profile?.role === 'setter' ? (
            <Link data-testid="contest-new" href="/contests/new" className="button">
              대회 개최
            </Link>
          ) : null}
        </div>

        {error ? <p className="error">대회 목록을 읽지 못했습니다: {error.message}</p> : null}

        {contests?.length ? (
          <ul className="list">
            {contests.map((c) => (
              <li key={c.id} className="list-item">
                <Link data-testid="contest-link" href={`/contests/${c.id}`}>
                  {c.title}
                </Link>
                <span className="muted">
                  {kst(c.starts_at)} ~ {kst(c.ends_at)}
                </span>
              </li>
            ))}
          </ul>
        ) : (
          <p className="muted">아직 열린 대회가 없습니다.</p>
        )}
      </section>

      {user ? null : <LoginBox />}
    </main>
  );
}
