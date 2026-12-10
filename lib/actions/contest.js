'use server';

// 대회·자료·문항·승인. 모든 쓰기는 Postgres 함수(security definer)로만 한다.
//   까닭: 규칙 검사 지점을 한 곳으로 모은다. 화면·서버 액션·정책에 흩어지면
//         한 곳만 빠져도 허점이 된다(DESIGN 1.3절, CLAUDE.md 3.1절).
//
// 결과는 대회 화면의 result 한 곳으로 모아 보인다(공고 2.6.6항).
//   「막힘」·「실패」는 함수가 돌려준 글을 그대로 쓴다.
import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';
import { toInstantISO } from '@/lib/time';

function go(path, message) {
  redirect(`${path}?r=${encodeURIComponent(message)}`);
}

// 함수가 돌려준 jsonb 를 result 글로 바꾼다.
function resultOf(error, data, fallback) {
  if (error) return `막힘: ${error.message}`;
  if (!data) return `막힘: ${fallback}`;
  if (data.ok === false) return String(data.result ?? `막힘: ${fallback}`);
  return String(data.result ?? '처리했습니다');
}

export async function createContest(formData) {
  const title = String(formData.get('title') ?? '');

  // R68: 시간대 표시가 없으면 한국 시각으로 읽는다.
  const startsAt = toInstantISO(formData.get('starts_at'));
  const endsAt = toInstantISO(formData.get('ends_at'));

  if (!startsAt || !endsAt) {
    go('/contests/new', '막힘: 시작 시각과 종료 시각을 넣어야 함');
  }

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_create_contest', {
    p_title: title,
    p_starts_at: startsAt,
    p_ends_at: endsAt,
  });

  if (error || !data?.ok) {
    go('/contests/new', resultOf(error, data, '대회를 개최하지 못했습니다'));
  }

  revalidatePath('/');
  go(`/contests/${data.contest_id}`, '대회를 저장했습니다');
}

export async function saveSource(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const sourceText = String(formData.get('source_text') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_save_source', {
    p_contest_id: contestId,
    p_source_text: sourceText,
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '자료를 저장하지 못했습니다'));
}

// question-save. **자료도 함께 저장한다**(DESIGN 5.9절).
//   까닭: 공고 2.6.4항은 자료가 문항 저장과 함께 저장되면 source-save 가 없어도 된다고
//         한다. 즉 채점 프로그램은 source-save 를 누르지 않을 수 있다. 자료가 없으면
//         근거 문장 검사(R52)가 실패해 승인→응시→제출→순위표가 모두 막힌다.
export async function saveQuestion(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const body = String(formData.get('body') ?? '');
  const choices = [1, 2, 3, 4].map((i) => String(formData.get(`choice_${i}`) ?? ''));
  const correctRaw = String(formData.get('correct_choice') ?? '').trim();
  const correct = Number.parseInt(correctRaw, 10);
  const sourceText = String(formData.get('source_text') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_save_question', {
    p_contest_id: contestId,
    p_body: body,
    p_choices: choices,
    p_correct_choice: Number.isNaN(correct) ? null : correct,
    p_criterion: String(formData.get('criterion') ?? ''),
    p_evidence: String(formData.get('evidence') ?? ''),
    p_evidence_source: String(formData.get('evidence_source') ?? ''),
    p_source_text: sourceText.trim() === '' ? null : sourceText,
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '문항을 저장하지 못했습니다'));
}

export async function updateQuestion(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const questionId = String(formData.get('question_id') ?? '');
  const choices = [1, 2, 3, 4].map((i) => String(formData.get(`choice_${i}`) ?? ''));
  const correct = Number.parseInt(String(formData.get('correct_choice') ?? ''), 10);

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_update_question', {
    p_question_id: questionId,
    p_body: String(formData.get('body') ?? ''),
    p_choices: choices,
    p_correct_choice: Number.isNaN(correct) ? null : correct,
    p_criterion: String(formData.get('criterion') ?? ''),
    p_evidence: String(formData.get('evidence') ?? ''),
    p_evidence_source: String(formData.get('evidence_source') ?? ''),
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '문항을 고치지 못했습니다'));
}

export async function deleteQuestion(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const questionId = String(formData.get('question_id') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_delete_question', {
    p_question_id: questionId,
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '문항을 지우지 못했습니다'));
}

// 승인. 검사 4가지(R51~R55)는 qz_approve_question 함수 안에서 한다.
//   화면에서만 검사하면 직접 요청으로 승인할 수 있다(R47).
export async function approveQuestion(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const questionId = String(formData.get('question_id') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_approve_question', {
    p_question_id: questionId,
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '승인하지 못했습니다'));
}

export async function unapproveQuestion(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const questionId = String(formData.get('question_id') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_unapprove_question', {
    p_question_id: questionId,
  });

  revalidatePath(`/contests/${contestId}`);
  go(`/contests/${contestId}`, resultOf(error, data, '승인을 취소하지 못했습니다'));
}
