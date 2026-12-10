// 화면 4: 대회 개최. 출제자만 본다(R7).
//   시각 칸은 datetime-local 이다. 채점 프로그램은 여기에 한국 시각을 넣는다(공고 2.6.10항).
//   시간대 표시가 없는 값을 서버가 +09:00으로 읽는다(lib/time.js, R68).
import { redirect } from 'next/navigation';
import Result from '@/app/_components/Result';
import { getViewer } from '@/lib/viewer';
import { createContest } from '@/lib/actions/contest';

export const dynamic = 'force-dynamic';

export default async function NewContestPage({ searchParams }) {
  const sp = await searchParams;
  const { user, profile } = await getViewer();

  if (!user) redirect('/login');
  if (!profile) redirect('/role');

  return (
    <main>
      <h1>대회 개최</h1>

      {/* 금지한 동작은 result 에 「막힘: 이유」로 보인다(공고 2.4절, R46) */}
      <Result message={sp?.r ? String(sp.r) : ''} />

      {profile.role === 'setter' ? (
        <form action={createContest} className="card stack">
          <label>
            대회 이름 (1~100자)
            <input data-testid="contest-title" name="title" type="text" maxLength={100} />
          </label>
          <label>
            시작 시각 (한국 시각)
            <input data-testid="contest-starts" name="starts_at" type="datetime-local" />
          </label>
          <label>
            종료 시각 (한국 시각)
            <input data-testid="contest-ends" name="ends_at" type="datetime-local" />
          </label>
          <p className="hint">
            시작 시각은 지금 이후여야 하고, 대회 길이는 6분 이상 24시간 이하여야 합니다.
          </p>
          <button data-testid="contest-save" type="submit">
            저장
          </button>
        </form>
      ) : (
        <p className="error">출제자만 대회를 개최할 수 있습니다.</p>
      )}
    </main>
  );
}
