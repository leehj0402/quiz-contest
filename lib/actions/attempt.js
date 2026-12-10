'use server';

// 응시 시작·답 저장·이탈 기록·제출. 모두 Postgres 함수로만 쓴다.
//   시각 판정(제한 시간 5분, 지각)은 함수 안에서 now()로 한다(R21, R25).
//   브라우저가 보낸 시각은 판정에 쓰지 않는다. 화면의 남은 시간은 안내용이다.
import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';

export async function startAttempt(formData) {
  const contestId = String(formData.get('contest_id') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_start_attempt', { p_contest_id: contestId });

  if (error) {
    redirect(`/contests/${contestId}?r=${encodeURIComponent(`막힘: ${error.message}`)}`);
  }
  if (!data?.ok) {
    // 조건 5가지(R6, R14, R15, R17, R18) 가운데 하나라도 어긋나면 「막힘」이다.
    redirect(
      `/contests/${contestId}?r=${encodeURIComponent(String(data?.result ?? '막힘: 응시를 시작하지 못했습니다'))}`,
    );
  }

  revalidatePath(`/contests/${contestId}`);
  redirect(`/contests/${contestId}/attempt`);
}

// 제출 전 답 임시 저장. 새로 고쳐도 고른 답이 남게 한다(R20).
export async function saveAnswer(attemptId, questionId, display) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_save_answer', {
    p_attempt_id: attemptId,
    p_question_id: questionId,
    p_display: display,
  });
  if (error) return { ok: false, result: `막힘: ${error.message}` };
  return data ?? { ok: false };
}

// 화면 이탈 기록(R30). 막지 않고 기록만 한다(R31).
export async function recordLeave(attemptId) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_record_leave', { p_attempt_id: attemptId });
  if (error) return { ok: false, leave_count: null };
  return data ?? { ok: false, leave_count: null };
}

// 제출. 지각도 거부하지 않고 접수한다(R23).
export async function submitAnswers(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const attemptId = String(formData.get('attempt_id') ?? '');

  // 보이는 자리 번호 1~4를 모은다. 섞기 전 번호로 되돌리는 일은 함수가 한다.
  const answers = {};
  for (const [key, value] of formData.entries()) {
    if (!key.startsWith('answer_')) continue;
    const questionId = key.slice('answer_'.length);
    const n = Number.parseInt(String(value), 10);
    if (!Number.isNaN(n)) answers[questionId] = n;
  }

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_submit_answers', {
    p_attempt_id: attemptId,
    p_answers: answers,
  });

  let message;
  if (error) message = `막힘: ${error.message}`;
  else if (!data) message = '막힘: 제출하지 못했습니다';
  else message = String(data.result ?? '막힘: 제출하지 못했습니다');

  revalidatePath(`/contests/${contestId}/attempt`);
  redirect(`/contests/${contestId}/attempt?r=${encodeURIComponent(message)}`);
}
