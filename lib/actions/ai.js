'use server';

// AI 문항 초안(R48, R49, R50, R81, S5).
//
// 오픈라우터 호출은 **서버 액션에서만** 한다.
//   까닭: 브라우저에서 호출하면 OPENROUTER_API_KEY 가 내려가 S1을 어기고
//         공고 3.2절 3번(총점 −5점)에도 걸린다. 이 파일은 'use server' 이므로
//         브라우저로 내려가지 않는다.
//
// 실패와 상한 초과는 모두 result 에 「실패: …」로 알리고 손으로 넣는 칸을 안내한다(R50).
//   공고 2.4절은 막힘을 「막힘」으로 보이라고 하지만 2.6.4항은 AI 초안 실패를 「실패」로
//   보이라고 한다. ai-draft 단추의 결과는 「실패」로 통일한다(DESIGN 7절).
import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';

const TIMEOUT_MS = 20000;
const MANUAL = '손으로 넣는 칸(본문·선택지·정답)으로 문항을 등록하십시오';

function finish(contestId, message) {
  revalidatePath(`/contests/${contestId}`);
  redirect(`/contests/${contestId}?r=${encodeURIComponent(message)}`);
}

function stripFence(text) {
  const t = String(text ?? '').trim();
  const m = t.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/);
  return m ? m[1] : t;
}

export async function aiDraft(formData) {
  const contestId = String(formData.get('contest_id') ?? '');
  const sourceText = String(formData.get('source_text') ?? '');

  if (sourceText.trim() === '') {
    finish(contestId, `실패: 자료 칸이 비어 있습니다. ${MANUAL}`);
  }

  const supabase = await createClient();

  // 1) 자료를 먼저 저장한다. 자료가 저장되어 있지 않으면 근거 문장 검사(R52)가
  //    성립하지 않아 초안을 승인할 수 없다. 이 호출이 소유자·시작 전 검사도 한다.
  const { data: saved, error: saveErr } = await supabase.rpc('qz_save_source', {
    p_contest_id: contestId,
    p_source_text: sourceText,
  });
  if (saveErr || !saved?.ok) {
    const why = saveErr ? saveErr.message : String(saved?.result ?? '자료를 저장하지 못했습니다');
    finish(contestId, `실패: ${why.replace(/^막힘:\s*/, '')}. ${MANUAL}`);
  }

  // 2) 호출 상한(S5). 통과하면 호출 기록을 남긴다.
  const { data: quota, error: quotaErr } = await supabase.rpc('qz_ai_quota', {
    p_contest_id: contestId,
  });
  if (quotaErr) {
    finish(contestId, `실패: ${quotaErr.message}. ${MANUAL}`);
  }
  if (!quota?.ok) {
    finish(contestId, String(quota?.result ?? `실패: 호출할 수 없습니다. ${MANUAL}`));
  }

  // 3) 키 확인. 키는 서버에만 둔다(NEXT_PUBLIC_ 접두어를 붙이지 않는다).
  const apiKey = process.env.OPENROUTER_API_KEY;
  if (!apiKey) {
    finish(contestId, `실패: 서버에 오픈라우터 키가 없습니다. ${MANUAL}`);
  }

  const model = process.env.OPENROUTER_MODEL || 'openai/gpt-4o-mini';

  // 4) 20초 제한. 오픈라우터가 응답하지 않을 때 화면이 멈춘 채 남지 않게 한다.
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);

  let draft = null;
  let failure = null;

  try {
    const response = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      signal: controller.signal,
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model,
        temperature: 0.2,
        response_format: { type: 'json_object' },
        messages: [
          {
            role: 'system',
            content:
              '너는 4지선다 퀴즈 문항을 만드는 도구다. 반드시 아래 열쇠만 가진 JSON 객체 하나로만 답한다. ' +
              '{"body":"문항 본문","choices":["선택지1","선택지2","선택지3","선택지4"],' +
              '"correct_choice":1,"criterion":"판단 기준","evidence":"자료에서 그대로 따온 한 문장",' +
              '"evidence_source":"근거의 출처"} ' +
              '규칙: (1) evidence 는 주어진 자료에 있는 문장을 글자 그대로 옮긴다. 고쳐 쓰지 않는다. ' +
              '(2) 선택지 4개는 서로 달라야 한다. (3) 본문이나 선택지에 「가장」·「최초」·「최고」·' +
              '「제일」·「최대」·「최소」를 쓰면 criterion 에 무엇으로 잰 것인지와 언제 기준인지를 적는다. ' +
              '(4) correct_choice 는 1~4 중 하나다. (5) 모든 글은 한국어로 쓴다.',
          },
          { role: 'user', content: `아래 자료로 문항 1개를 만들어라.\n\n자료:\n${sourceText}` },
        ],
      }),
    });

    if (!response.ok) {
      const text = await response.text().catch(() => '');
      failure = `오픈라우터가 ${response.status}로 응답했습니다${text ? ` (${text.slice(0, 160)})` : ''}`;
    } else {
      const payload = await response.json();
      const content = payload?.choices?.[0]?.message?.content;
      if (!content) {
        failure = '오픈라우터 응답에 내용이 없습니다';
      } else {
        try {
          draft = JSON.parse(stripFence(content));
        } catch {
          failure = 'AI가 돌려준 글을 JSON으로 읽지 못했습니다';
        }
      }
    }
  } catch (e) {
    failure =
      e?.name === 'AbortError'
        ? '오픈라우터가 20초 안에 응답하지 않았습니다'
        : `오픈라우터를 부르지 못했습니다 (${e?.message ?? '알 수 없는 까닭'})`;
  } finally {
    clearTimeout(timer);
  }

  if (failure) {
    finish(contestId, `실패: ${failure}. ${MANUAL}`);
  }

  // 5) 모양 확인
  const choices = Array.isArray(draft?.choices) ? draft.choices.map((c) => String(c ?? '')) : [];
  const correct = Number.parseInt(String(draft?.correct_choice ?? ''), 10);
  if (
    !draft?.body ||
    choices.length !== 4 ||
    choices.some((c) => c.trim() === '') ||
    Number.isNaN(correct) ||
    correct < 1 ||
    correct > 4
  ) {
    finish(contestId, `실패: AI 초안의 모양이 맞지 않습니다. ${MANUAL}`);
  }

  // 6) 저장은 손으로 넣은 문항과 **같은 함수**를 쓴다.
  //    까닭: AI 결과라고 다른 경로로 저장하면 승인 검사를 비껴갈 틈이 생긴다(R55).
  //    approved 의 기본값이 false 이므로 초안으로 저장된다(R10).
  const { data: savedQuestion, error: questionErr } = await supabase.rpc('qz_save_question', {
    p_contest_id: contestId,
    p_body: String(draft.body),
    p_choices: choices,
    p_correct_choice: correct,
    p_criterion: String(draft.criterion ?? ''),
    p_evidence: String(draft.evidence ?? ''),
    p_evidence_source: String(draft.evidence_source ?? ''),
    p_source_text: sourceText,
  });

  if (questionErr || !savedQuestion?.ok) {
    const why = questionErr
      ? questionErr.message
      : String(savedQuestion?.result ?? '초안을 저장하지 못했습니다');
    finish(contestId, `실패: ${why.replace(/^막힘:\s*/, '')}. ${MANUAL}`);
  }

  finish(contestId, 'AI 초안을 초안 목록에 넣었습니다. 내용을 확인한 뒤 승인하십시오');
}
