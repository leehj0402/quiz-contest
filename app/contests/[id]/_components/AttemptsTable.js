// 출제자가 보는 응시 목록. 공고 2.6.1항에 따라 대회 화면에 둔다.
//   응시마다 화면을 벗어난 횟수(leave-count)를 둔다(R32).
//   답안 내용은 주지 않는다 — qz_contest_attempts 가 담지 않는다(R38).
import { kst } from '@/lib/time';

export default function AttemptsTable({ attempts }) {
  return (
    <section>
      <h2>응시 목록</h2>
      {attempts.length === 0 ? (
        <p className="muted">아직 응시가 없습니다.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>이름</th>
              <th>점수</th>
              <th>제출</th>
              <th>화면 벗어난 횟수</th>
            </tr>
          </thead>
          <tbody>
            {attempts.map((a, i) => (
              <tr key={i}>
                <td>{a.player_name}</td>
                <td>{a.player_score ?? '-'}</td>
                <td>
                  {a.submitted ? `${kst(a.submitted)}${a.is_late ? ' (지각)' : ''}` : '미제출'}
                </td>
                <td data-testid="leave-count">{a.leaves ?? 0}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      <p className="hint">
        화면을 벗어난 횟수는 기록만 하며 점수에 영향을 주지 않습니다(R31).
      </p>
    </section>
  );
}
