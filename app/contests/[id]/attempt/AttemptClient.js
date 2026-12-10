'use client';

// 응시 화면의 브라우저 쪽. 하는 일 3가지.
//   1) 고른 답을 바로 저장한다 → 새로 고쳐도 같은 응시를 이어 푼다(R20)
//   2) 화면 이탈을 센다 → visibilitychange 와 blur 를 함께 보고, 한 번 벗어난 것은 한 번만 센다
//   3) 남은 시간을 보여 준다 → **안내용이다.** 지각 판정은 서버가 now()로 한다(R25)
import { useCallback, useEffect, useRef, useState } from 'react';
import { recordLeave, saveAnswer, submitAnswers } from '@/lib/actions/attempt';

export default function AttemptClient({ attempt, contestId }) {
  const submitted = Boolean(attempt.submitted_at);

  const [leaveCount, setLeaveCount] = useState(attempt.leave_count ?? 0);
  const [remain, setRemain] = useState(() =>
    Math.max(0, Math.floor((new Date(attempt.deadline_at) - new Date(attempt.server_now)) / 1000)),
  );

  // away: 지금 화면을 벗어난 상태인가.
  //   까닭: visibilitychange 와 blur 가 동시에 뜨는 경우가 흔하다. 상태를 두지 않으면
  //         한 번 벗어난 것이 2로 기록된다. 횟수는 출제자의 판단 근거이므로 부풀면 안 된다.
  const away = useRef(false);
  const busy = useRef(false);

  const leave = useCallback(async () => {
    if (submitted) return; // 제출 뒤에는 세지 않는다
    if (away.current || busy.current) return;
    away.current = true;
    busy.current = true;
    try {
      const res = await recordLeave(attempt.attempt_id);
      if (res?.ok && typeof res.leave_count === 'number') setLeaveCount(res.leave_count);
    } finally {
      busy.current = false;
    }
  }, [attempt.attempt_id, submitted]);

  const back = useCallback(() => {
    away.current = false;
  }, []);

  useEffect(() => {
    if (submitted) return undefined;

    const onVisibility = () => {
      if (document.hidden) leave();
      else back();
    };
    document.addEventListener('visibilitychange', onVisibility);
    window.addEventListener('blur', leave);
    window.addEventListener('focus', back);

    return () => {
      document.removeEventListener('visibilitychange', onVisibility);
      window.removeEventListener('blur', leave);
      window.removeEventListener('focus', back);
    };
  }, [leave, back, submitted]);

  useEffect(() => {
    if (submitted) return undefined;
    const t = setInterval(() => {
      setRemain((v) => (v > 0 ? v - 1 : 0));
    }, 1000);
    return () => clearInterval(t);
  }, [submitted]);

  const onPick = (questionId, display) => {
    if (submitted) return;
    saveAnswer(attempt.attempt_id, questionId, display);
  };

  const mm = String(Math.floor(remain / 60)).padStart(2, '0');
  const ss = String(remain % 60).padStart(2, '0');

  return (
    <>
      {/* R33: 응시자에게 자기 이탈 횟수를 보여 준다 */}
      <p className="notice">
        응시 화면을 {leaveCount}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.
      </p>

      {submitted ? (
        <p className="notice">이미 제출했습니다. 답안은 고칠 수 없습니다(R19).</p>
      ) : (
        <p className="notice">
          남은 시간 {mm}:{ss} (안내용입니다. 제한 시간 판정은 서버 시각으로 합니다)
        </p>
      )}

      <form action={submitAnswers}>
        <input type="hidden" name="contest_id" value={contestId} />
        <input type="hidden" name="attempt_id" value={attempt.attempt_id} />

        {attempt.questions.map((q, i) => (
          // R80: attempt-question 은 보이는 순서대로 붙인다
          <div key={q.question_id} data-testid="attempt-question" className="question">
            <p className="body">
              {i + 1}. {q.body}
            </p>
            <div className="choices">
              {q.choices.map((c) => (
                // R80: answer-choice 는 문항마다 4개
                <label key={c.display}>
                  <input
                    data-testid="answer-choice"
                    type="radio"
                    name={`answer_${q.question_id}`}
                    value={c.display}
                    defaultChecked={q.my_display === c.display}
                    disabled={submitted}
                    onChange={() => onPick(q.question_id, c.display)}
                  />
                  <span>{c.text}</span>
                </label>
              ))}
            </div>
          </div>
        ))}

        <button data-testid="submit-answers" type="submit" disabled={submitted}>
          답안 제출
        </button>
      </form>
    </>
  );
}
