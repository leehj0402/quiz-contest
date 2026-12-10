// 화면 7: 내 답안. 그 응시의 응시자만 본다.
//
// 정답 공개 시각(종료 시각 + 5분) 전에는 qz_my_answers 가 **응답에 정답과 정오를
// 담지 않는다**(R36). 화면에서 가리는 것이 아니므로 개발자 도구로도 보이지 않는다.
//
// R63: 공개 전에는 my-answer-row 안에 「정답」·「오답」·「맞음」·「틀림」·✓ 같은 글을
//      두지 않는다. 그래서 공개 전 행에는 문항 본문과 내가 고른 선택지만 그린다.
import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { getViewer } from '@/lib/viewer';
import { kst } from '@/lib/time';

export const dynamic = 'force-dynamic';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function MyAnswersPage({ params }) {
  const { id } = await params;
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

  const { data } = await supabase.rpc('qz_my_answers', { p_contest_id: id });
  const attempt = data?.attempt ?? null;
  const revealed = Boolean(attempt?.revealed);

  return (
    <main>
      <h1>{contest.title} — 내 답안</h1>

      {attempt ? (
        <>
          <p className="muted">
            {attempt.submitted_at ? `제출 ${kst(attempt.submitted_at)}` : '아직 제출하지 않았습니다'}
            {attempt.late ? ' · 지각 제출이어서 0점입니다' : ''}
            {revealed ? '' : ` · 공개 예정 시각 ${kst(attempt.reveal_at)}`}
          </p>

          {/* my-answers 안에 my-score 와 my-answer-row 를 둔다(공고 2.6.7항) */}
          <section data-testid="my-answers" className="card">
            <p>
              내 점수 <strong data-testid="my-score">{attempt.score ?? '-'}</strong>
            </p>

            {attempt.rows.map((row) => (
              <div key={row.question_id} data-testid="my-answer-row" className="question">
                <p className="body">{row.body}</p>
                <p>
                  내가 고른 선택지{' '}
                  <span data-testid="my-choice">{row.my_text ?? '(고르지 않았습니다)'}</span>
                </p>

                {/* R64: correct-choice 는 공개 시각 뒤에만 그린다 */}
                {revealed ? (
                  <p>
                    정답 선택지 <span data-testid="correct-choice">{row.correct_text}</span>
                  </p>
                ) : null}
              </div>
            ))}
          </section>

          {revealed ? null : (
            <p className="hint">
              문항별로 맞았는지 틀렸는지는 공개 시각이 지난 뒤에 보입니다(R36).
            </p>
          )}
        </>
      ) : (
        <p className="notice">이 대회의 응시 기록이 없습니다.</p>
      )}

      <p className="row">
        <Link href={`/contests/${id}`}>대회 화면으로</Link>
        <Link href={`/contests/${id}/leaderboard`}>순위표</Link>
      </p>
    </main>
  );
}
