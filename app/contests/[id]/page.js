// 화면 5: 대회 화면. 공고 2.6.1항은 아래를 이 화면에 두라고 한다.
//   - 문항 넣기 칸, 승인 단추, 응시 시작 단추
//   - 출제자가 보는 응시 목록(또는 그 링크)
// 외부인도 이 화면을 거쳐 순위표로 갈 수 있어야 한다(R3, R59).
import Link from 'next/link';
import { notFound } from 'next/navigation';
import Result from '@/app/_components/Result';
import SetterForm from './_components/SetterForm';
import QuestionLists from './_components/QuestionLists';
import AttemptsTable from './_components/AttemptsTable';
import PlayerPanel from './_components/PlayerPanel';
import Leaderboard from '@/app/_components/Leaderboard';
import { getViewer } from '@/lib/viewer';
import { kst } from '@/lib/time';

export const dynamic = 'force-dynamic';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function ContestPage({ params, searchParams }) {
  const { id } = await params;
  const sp = await searchParams;
  if (!UUID.test(id)) notFound();

  const { supabase, user, profile } = await getViewer();

  // qz_contests 는 「누구나 select」 정책이다. 이 표에는 비밀이 없다(DESIGN 3.2절).
  const { data: contest } = await supabase
    .from('qz_contests')
    .select('id, title, starts_at, ends_at, setter_id')
    .eq('id', id)
    .maybeSingle();

  if (!contest) notFound();

  // 승인 문항 수와 서버 시각은 함수에서 받는다. 문항·정답·자료는 담기지 않는다.
  const { data: summary } = await supabase.rpc('qz_contest_summary', { p_contest_id: id });

  const serverNow = summary?.server_now ? new Date(summary.server_now) : new Date();
  const started = serverNow >= new Date(contest.starts_at);
  const ended = serverNow >= new Date(contest.ends_at);

  const isSetter = Boolean(user) && contest.setter_id === user.id;

  // 출제자만 읽힌다. 정책이 「그 대회 출제자만」이므로 남이 부르면 빈 배열이다(R34).
  let questions = [];
  let sourceText = '';
  let attempts = [];
  if (isSetter) {
    const { data: qs } = await supabase
      .from('qz_questions')
      .select('id, body, choices, correct_choice, approved, criterion, evidence, evidence_source')
      .eq('contest_id', id)
      .order('created_at', { ascending: true });
    questions = qs ?? [];

    const { data: src } = await supabase
      .from('qz_contest_sources')
      .select('source_text')
      .eq('contest_id', id)
      .maybeSingle();
    sourceText = src?.source_text ?? '';

    const { data: at } = await supabase.rpc('qz_contest_attempts', { p_contest_id: id });
    attempts = at ?? [];
  }

  // 응시자의 응시 상태. qz_attempts 정책은 「본인 것만」이다(R38).
  let myAttempt = null;
  if (user && profile?.role === 'player') {
    const { data: mine } = await supabase
      .from('qz_attempts')
      .select('id, submitted_at')
      .eq('contest_id', id)
      .eq('player_id', user.id)
      .maybeSingle();
    myAttempt = mine ?? null;
  }

  // 순위표는 외부인도 본다(R44). 함수가 순위·이름·점수·걸린 시간만 준다.
  const { data: board } = await supabase.rpc('qz_leaderboard', { p_contest_id: id });

  return (
    <main>
      <h1>{contest.title}</h1>

      {/* R11: 시작 시각과 종료 시각을 대회 화면에 보여 준다 */}
      <p className="muted">
        시작 {kst(contest.starts_at)} · 종료 {kst(contest.ends_at)} · 승인 문항{' '}
        {summary?.approved_count ?? 0}개
      </p>

      {/* result 는 이 화면에 1개만 둔다(공고 2.6.6항) */}
      <Result message={sp?.r ? String(sp.r) : ''} />

      {isSetter ? (
        <>
          {started ? (
            <p className="notice">
              대회가 시작되었습니다. 문항·정답·자료를 더하거나 고치거나 승인할 수 없습니다(R16).
            </p>
          ) : (
            <SetterForm contestId={id} sourceText={sourceText} />
          )}

          <QuestionLists contestId={id} questions={questions} editable={!started} />
          <AttemptsTable attempts={attempts} />
        </>
      ) : null}

      {profile?.role === 'player' ? <PlayerPanel contestId={id} myAttempt={myAttempt} /> : null}

      {user && !isSetter && profile?.role === 'setter' ? (
        <p className="notice">자기가 만든 대회의 문항만 등록하거나 고칠 수 있습니다(R8).</p>
      ) : null}

      <Leaderboard rows={board ?? []} />

      <p className="row">
        {/* 순위표를 이 화면에도 두고 전용 화면으로 가는 링크도 둔다(공고 2.6.8항) */}
        <Link data-testid="leaderboard-link" href={`/contests/${id}/leaderboard`}>
          순위표 화면으로
        </Link>
        <Link href="/">대회 목록으로</Link>
        {ended ? <span className="muted">끝난 대회입니다.</span> : null}
      </p>
    </main>
  );
}
