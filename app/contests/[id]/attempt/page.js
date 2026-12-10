// 화면 6: 응시 화면. 그 응시의 응시자만 본다.
//   qz_get_attempt 가 이미 있는 응시를 돌려주므로, 새로 고치거나 다시 들어와도
//   같은 응시를 이어 푼다(R20). 새 응시를 만드는 경로는 qz_start_attempt 뿐이다.
//   응답에 correct_choice 가 담기지 않는다(R34) — 화면에서 가리는 것이 아니다.
import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import Result from '@/app/_components/Result';
import AttemptClient from './AttemptClient';
import { getViewer } from '@/lib/viewer';

export const dynamic = 'force-dynamic';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function AttemptPage({ params, searchParams }) {
  const { id } = await params;
  const sp = await searchParams;
  if (!UUID.test(id)) notFound();

  const { supabase, user, profile } = await getViewer();
  if (!user) redirect('/login');
  if (!profile) redirect('/role');

  const { data: contest } = await supabase
    .from('qz_contests')
    .select('id, title')
    .eq('id', id)
    .maybeSingle();
  if (!contest) notFound();

  const { data, error } = await supabase.rpc('qz_get_attempt', { p_contest_id: id });
  const attempt = data?.attempt ?? null;

  return (
    <main>
      <h1>{contest.title} — 응시</h1>

      {/* result 는 이 화면에 1개만 둔다. 제출은 「제출」, 지각은 「지각」으로 시작한다 */}
      <Result message={sp?.r ? String(sp.r) : ''} />

      {error ? <p className="error">응시를 읽지 못했습니다: {error.message}</p> : null}

      {attempt ? (
        <AttemptClient attempt={attempt} contestId={id} />
      ) : (
        <p className="notice">
          이 대회에 응시를 시작하지 않았습니다. 대회 화면에서 응시를 시작하십시오.
        </p>
      )}

      <p className="row">
        <Link href={`/contests/${id}`}>대회 화면으로</Link>
        {attempt?.submitted_at ? (
          <Link data-testid="my-answers-link" href={`/contests/${id}/my-answers`}>
            내 답안 보기
          </Link>
        ) : null}
      </p>
    </main>
  );
}
