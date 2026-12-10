// 대회 화면의 자료 칸과 문항 넣기 칸. 그 대회 출제자에게만, 시작 전에만 보인다(R16, R46).
//
// 양식 1개에 자료와 문항을 함께 둔다.
//   까닭: 공고 2.6.10항의 채점 흐름은 「양식 1개에 본문·선택지·정답·판단 기준·근거
//         문장·근거의 출처를 채워 question-save 로 저장」이다(R69). 자료 칸이 같은
//         양식 안에 있어야 question-save 한 번으로 자료까지 저장된다(DESIGN 5.9절).
import { saveQuestion, saveSource } from '@/lib/actions/contest';
import { aiDraft } from '@/lib/actions/ai';

export default function SetterForm({ contestId, sourceText }) {
  return (
    <form action={saveQuestion} className="card stack">
      <input type="hidden" name="contest_id" value={contestId} />

      <h2>자료와 문항 넣기</h2>

      <label>
        대회의 자료 (붙여 넣은 글, 20000자까지)
        <textarea
          data-testid="source-text"
          name="source_text"
          maxLength={20000}
          rows={6}
          defaultValue={sourceText ?? ''}
          placeholder="문항의 근거 문장이 들어 있는 글을 붙여 넣습니다."
        />
      </label>
      <p className="hint">
        근거 문장은 이 자료에 <strong>그대로</strong> 있어야 승인됩니다(R52). 문항을 저장하면
        자료도 함께 저장됩니다.
      </p>
      <div className="row">
        <button data-testid="source-save" type="submit" formAction={saveSource} formNoValidate>
          자료만 저장
        </button>
        {/* R81: 누르면 source-text 의 자료로 초안을 만든다. 호출은 서버 액션에서만 한다 */}
        <button data-testid="ai-draft" type="submit" formAction={aiDraft} formNoValidate>
          AI로 문항 초안 만들기
        </button>
      </div>
      <p className="hint">
        AI 초안도 초안으로 저장되며 승인 검사를 똑같이 받습니다(R10, R55). 호출이 실패하면
        아래 손으로 넣는 칸을 쓰십시오(R49, R50).
      </p>

      <hr />

      <label>
        본문 (1~1000자)
        <textarea data-testid="question-body" name="body" maxLength={1000} rows={3} />
      </label>

      <label>
        선택지 1
        <input data-testid="question-choice-1" name="choice_1" type="text" maxLength={200} />
      </label>
      <label>
        선택지 2
        <input data-testid="question-choice-2" name="choice_2" type="text" maxLength={200} />
      </label>
      <label>
        선택지 3
        <input data-testid="question-choice-3" name="choice_3" type="text" maxLength={200} />
      </label>
      <label>
        선택지 4
        <input data-testid="question-choice-4" name="choice_4" type="text" maxLength={200} />
      </label>

      <label>
        정답 (선택지 번호)
        <select data-testid="question-correct" name="correct_choice" defaultValue="1">
          <option value="1">1</option>
          <option value="2">2</option>
          <option value="3">3</option>
          <option value="4">4</option>
        </select>
      </label>

      <label>
        판단 기준 (최상급 표현이 있으면 반드시 적습니다)
        <input data-testid="question-criterion" name="criterion" type="text" maxLength={300} />
      </label>
      <label>
        근거 문장 (자료에서 그대로 따온 문장)
        <textarea data-testid="question-evidence" name="evidence" maxLength={500} rows={2} />
      </label>
      <label>
        근거의 출처
        <input
          data-testid="question-evidence-source"
          name="evidence_source"
          type="text"
          maxLength={300}
        />
      </label>

      <button data-testid="question-save" type="submit">
        문항 저장
      </button>
      <p className="hint">저장하면 초안이 됩니다. 승인은 아래 초안 목록에서 합니다(R10).</p>
    </form>
  );
}
