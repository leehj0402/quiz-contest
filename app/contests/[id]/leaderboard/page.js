// 화면 8: 순위표. **외부인도 볼 수 있어야 한다**(R44).
//   qz_leaderboard 의 실행 권한을 anon 에게도 주었다(DESIGN 3.4절).
import Link from 'next/link';
import { notFound } from 'next/navigation';
import Leaderboard from '@/app/_components/Leaderboard';
import { createClient } from '@/lib/supabase/server';
import { kst } from '@/lib/time';

export const dynamic = 'force-dynamic';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function LeaderboardPage({ params }) {
  const { id } = await params;
  if (!UUID.test(id)) notFound();

  const supabase = await createClient();

  const { data: contest } = await supabase
    .from('qz_contests')
    .select('id, title, starts_at, ends_at')
    .eq('id', id)
    .maybeSingle();
  if (!contest) notFound();

  const { data: rows } = await supabase.rpc('qz_leaderboard', { p_contest_id: id });

  return (
    <main>
      <h1>{contest.title} — 순위표</h1>
      <p className="muted">
        시작 {kst(contest.starts_at)} · 종료 {kst(contest.ends_at)}
      </p>

      <Leaderboard rows={rows ?? []} />

      <p className="row">
        <Link href={`/contests/${id}`}>대회 화면으로</Link>
        <Link href="/">대회 목록으로</Link>
      </p>
    </main>
  );
}
