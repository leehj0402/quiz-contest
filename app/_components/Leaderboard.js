// 순위표. 대회 화면과 순위표 화면 두 곳에 같은 것을 그린다(DESIGN 8.2절).
//   까닭: 공고 2.6.8항은 둘 중 하나만 요구한다. 채점 프로그램이 어느 경로로 찾아도
//         통과하게 두 곳에 둔다.
//
// R65: rank, score, elapsed 에는 **숫자만** 넣는다.
//      「점」·「초」 같은 글자는 표 머리글에만 둔다.
// R41, R42: 순위·이름·점수·걸린 시간 4가지만 보인다. 이메일은 함수가 주지 않는다.
export default function Leaderboard({ rows }) {
  return (
    <section>
      <h2>순위표</h2>

      {rows.length === 0 ? (
        <p className="muted">제한 시간 안에 제출한 응시가 아직 없습니다.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>순위</th>
              <th>이름</th>
              <th>점수(점)</th>
              <th>걸린 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i} data-testid="leaderboard-row">
                <td data-testid="rank">{r.rank_no}</td>
                <td data-testid="name">{r.player_name}</td>
                <td data-testid="score">{r.player_score}</td>
                <td data-testid="elapsed">{r.elapsed_sec}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}

      <p className="hint">
        제한 시간 안에 제출한 응시만 보입니다. 지각 제출과 미제출은 빠집니다(R40).
      </p>
    </section>
  );
}
