// 초안 목록과 승인된 문항 목록.
//
// R60: question-approve 는 **초안마다 1개**만 두고 승인한 문항에는 두지 않는다.
//      승인 취소 단추에는 다른 표지(question-unapprove)를 붙인다.
//      question-unapprove 는 공고 목록에 없는 이름이다. 공고 2.6절은 「목록에 없는
//      요소에는 붙이지 않아도 됨」이라고만 하므로 어긋나지 않는다(DESIGN 8.2절).
import { approveQuestion, deleteQuestion, unapproveQuestion } from '@/lib/actions/contest';

function ChoiceList({ choices, correct }) {
  return (
    <ol className="muted">
      {(choices ?? []).map((c, i) => (
        <li key={i}>
          {c}
          {i + 1 === correct ? ' ← 출제자가 넣은 정답' : ''}
        </li>
      ))}
    </ol>
  );
}

export default function QuestionLists({ contestId, questions, editable }) {
  const drafts = questions.filter((q) => !q.approved);
  const approved = questions.filter((q) => q.approved);

  return (
    <>
      <section>
        <h2>초안 ({drafts.length}개)</h2>
        {drafts.length === 0 ? (
          <p className="muted">초안이 없습니다.</p>
        ) : (
          <ul className="list">
            {drafts.map((q) => (
              <li key={q.id} className="list-item column">
                <div>
                  <p className="body">{q.body}</p>
                  <ChoiceList choices={q.choices} correct={q.correct_choice} />
                  <p className="muted">
                    판단 기준: {q.criterion || '(없음)'} / 근거 문장: {q.evidence || '(없음)'} /
                    근거의 출처: {q.evidence_source || '(없음)'}
                  </p>
                </div>
                {editable ? (
                  <div className="row">
                    <form action={approveQuestion}>
                      <input type="hidden" name="contest_id" value={contestId} />
                      <input type="hidden" name="question_id" value={q.id} />
                      <button data-testid="question-approve" type="submit">
                        승인
                      </button>
                    </form>
                    <form action={deleteQuestion}>
                      <input type="hidden" name="contest_id" value={contestId} />
                      <input type="hidden" name="question_id" value={q.id} />
                      <button type="submit">삭제</button>
                    </form>
                  </div>
                ) : null}
              </li>
            ))}
          </ul>
        )}
      </section>

      <section>
        <h2>승인된 문항 ({approved.length}개)</h2>
        {approved.length === 0 ? (
          <p className="muted">승인된 문항이 없습니다.</p>
        ) : (
          <ul className="list">
            {approved.map((q) => (
              <li key={q.id} className="list-item column">
                <div>
                  <p className="body">{q.body}</p>
                  <ChoiceList choices={q.choices} correct={q.correct_choice} />
                </div>
                {editable ? (
                  <form action={unapproveQuestion}>
                    <input type="hidden" name="contest_id" value={contestId} />
                    <input type="hidden" name="question_id" value={q.id} />
                    <button data-testid="question-unapprove" type="submit">
                      승인 취소
                    </button>
                  </form>
                ) : null}
              </li>
            ))}
          </ul>
        )}
      </section>
    </>
  );
}
