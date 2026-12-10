// 대회 화면의 응시자 칸.
//
// R61: start-attempt 는 **새 응시를 시작하는 단추에만** 붙인다.
//      이어 푸는 단추에는 공고에 없는 이름 resume-attempt 를 붙인다(DESIGN 8.2절).
// 응시 시작 조건 5가지(R6, R14, R15, R17, R18)는 qz_start_attempt 함수가 검사한다.
//      단추를 숨기는 것으로 막지 않는다. 누르면 result 에 「막힘: 이유」가 보인다(R46, R47).
import Link from 'next/link';
import { startAttempt } from '@/lib/actions/attempt';

export default function PlayerPanel({ contestId, myAttempt }) {
  const submitted = Boolean(myAttempt?.submitted_at);

  return (
    <section className="card">
      <h2>응시</h2>

      {!myAttempt ? (
        <form action={startAttempt} className="stack">
          <input type="hidden" name="contest_id" value={contestId} />
          <button data-testid="start-attempt" type="submit">
            응시 시작
          </button>
          <p className="hint">
            대회가 진행 중이고 승인 문항이 5~20개일 때만 시작할 수 있습니다. 한 대회에 한 번만
            응시할 수 있습니다.
          </p>
        </form>
      ) : null}

      {myAttempt && !submitted ? (
        <p className="row">
          <Link data-testid="resume-attempt" href={`/contests/${contestId}/attempt`} className="button">
            이어 풀기
          </Link>
          <span className="hint">이미 시작한 응시입니다. 새 응시는 시작할 수 없습니다(R18).</span>
        </p>
      ) : null}

      {submitted ? <p className="hint">답안을 제출했습니다. 답안은 고칠 수 없습니다(R19).</p> : null}

      <p className="row">
        <Link data-testid="my-answers-link" href={`/contests/${contestId}/my-answers`}>
          내 답안 보기
        </Link>
      </p>
    </section>
  );
}
