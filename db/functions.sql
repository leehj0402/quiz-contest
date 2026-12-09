-- =============================================================================
-- 공정한 온라인 퀴즈 대회 웹 앱 - 함수
--
-- 근거: docs/DESIGN.md 4절(함수 목록), 5절(규칙 구현)
--       docs/PRD.md (R1~R81, S1~S6)
--       docs/기말 과제 공고 261126.md (커밋 890dd1e)
--
-- 먼저 db/schema.sql을 실행한 뒤 이 파일을 실행한다.
--
-- 설계의 뼈대
--   1) 모든 쓰기는 이 파일의 함수로만 한다. 테이블 쓰기 권한은 schema.sql에서 거뒀다.
--   2) 모든 함수에 security definer 와 set search_path = public 을 붙인다.
--      - security definer: 함수 소유자 권한으로 실행되므로 RLS를 지나 동작한다.
--        그래서 규칙 검사를 함수가 직접 해야 한다.
--      - set search_path: 없으면 호출자가 search_path를 바꿔 같은 이름의 가짜 테이블을
--        앞세워 소유자 권한으로 실행시킬 수 있다(권한 상승).
--   3) 시각 판정은 now()만 쓴다. 인자로 받은 시각을 판정에 쓰지 않는다(R25).
--   4) 돌려주는 값은 jsonb 한 가지로 통일한다.
--        { "ok": true|false, "result": "<화면에 보일 글>", ... }
--      result의 첫 낱말은 공고 2.6.6항이 정한 「제출」·「지각」·「막힘」·「실패」만 쓴다.
--      성공한 저장·승인은 그 네 낱말을 쓰지 않는다(채점 프로그램이 오해하지 않게).
-- =============================================================================


-- =============================================================================
-- 1. 보조 함수
-- =============================================================================

-- 1.1 공백 정리: 연속 공백을 하나로 줄이고 앞뒤 공백을 없앤다.
--   근거 문장 비교(R52)와 선택지 중복 비교(R54)에 쓴다.
--   까닭: 자료를 붙여 넣으면 줄바꿈과 연속 공백이 섞인다. 글자 그대로 비교하면
--         실제로 자료에 있는 문장도 "없다"고 판정된다. 반대로 공백을 모두 지우면
--         서로 다른 문장이 같다고 판정될 수 있어, 공백을 하나로 줄이는 중간 방식을 쓴다.
create or replace function qz_norm(p_text text)
returns text
language sql
immutable
as $$
  select btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g'));
$$;

comment on function qz_norm(text) is '연속 공백을 하나로 줄이고 앞뒤 공백 제거. R52, R54 비교에 쓴다.';


-- 1.2 결과 만들기
create or replace function qz_blocked(p_why text)
returns jsonb
language sql
immutable
as $$
  -- 공고 2.4절: 금지한 동작은 result에 「막힘」을 보여 준다.
  select jsonb_build_object('ok', false, 'result', '막힘: ' || p_why);
$$;

create or replace function qz_ok(p_message text)
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object('ok', true, 'result', p_message);
$$;


-- 1.3 정답 공개 시각 = 종료 시각 + 제한 시간(5분)  [R34]
--   까닭: 한 곳에만 정의한다. 여러 곳에서 ends_at + 5분을 반복해 쓰면
--         한 곳만 틀려도 정답이 일찍 새어 나간다.
create or replace function qz_reveal_at(p_contest_id uuid)
returns timestamptz
language sql
stable
security definer
set search_path = public
as $$
  select ends_at + interval '5 minutes'
  from qz_contests
  where id = p_contest_id;
$$;

comment on function qz_reveal_at(uuid) is '정답 공개 시각. ends_at + 5분(R34).';


-- 1.4 내 역할  [R5]
create or replace function qz_my_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role from qz_profiles where user_id = auth.uid();
$$;


-- 1.5 시작 전 잠금 검사  [R8, R16]
--   돌려주는 값: null이면 통과, 아니면 막힘 사유
--   까닭: 시작 시각이 지나면 출제자도 문항·정답·시각·자료를 고칠 수 없다. 이 검사를
--         보조 함수 하나로 모아, 쓰기 함수를 새로 더할 때 한 줄만 넣으면 되게 한다.
create or replace function qz_assert_before_start(p_contest_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_setter uuid;
  v_starts timestamptz;
begin
  if auth.uid() is null then
    return '로그인이 필요함';
  end if;

  select setter_id, starts_at into v_setter, v_starts
  from qz_contests where id = p_contest_id;

  if v_setter is null then
    return '대회가 없음';
  end if;
  -- R8: 자기가 만든 대회만 고칠 수 있다
  if v_setter <> auth.uid() then
    return '남의 대회임';
  end if;
  -- R16: 시작 시각이 지나면 고칠 수 없다
  if now() >= v_starts then
    return '대회가 시작되어 고칠 수 없음';
  end if;

  return null;
end;
$$;

comment on function qz_assert_before_start(uuid) is '소유자이고 시작 전인지 검사. null이면 통과(R8, R16).';


-- =============================================================================
-- 2. 쓰기 함수 - 등록과 대회 개최
-- =============================================================================

-- 2.1 역할 등록  [R4, R5]
--   역할은 한 번만 정하고 바꿀 수 없다. 이미 행이 있으면 거부한다.
--   qz_profiles에 update 권한이 없으므로 다른 경로도 없다.
create or replace function qz_register(p_display_name text, p_role text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid  uuid := auth.uid();
  v_name text := btrim(coalesce(p_display_name, ''));
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;
  -- R4: 처음 정한 뒤에는 바꿀 수 없다
  if exists (select 1 from qz_profiles where user_id = v_uid) then
    return qz_blocked('역할은 한 번 정하면 바꿀 수 없음');
  end if;
  if p_role is null or p_role not in ('setter', 'player') then
    return qz_blocked('역할은 setter 또는 player여야 함');
  end if;
  -- S4: 입력 길이 제한
  if char_length(v_name) < 1 or char_length(v_name) > 30 then
    return qz_blocked('표시 이름은 1~30자여야 함');
  end if;

  insert into qz_profiles (user_id, display_name, role)
  values (v_uid, v_name, p_role);

  return jsonb_build_object('ok', true, 'result', '등록됨', 'role', p_role);
exception
  when unique_violation then
    -- 같은 요청이 동시에 두 번 와도 두 번째는 반드시 실패한다
    return qz_blocked('역할은 한 번 정하면 바꿀 수 없음');
end;
$$;


-- 2.2 대회 개최  [R7, R12, R13]
create or replace function qz_create_contest(
  p_title     text,
  p_starts_at timestamptz,
  p_ends_at   timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_title text := btrim(coalesce(p_title, ''));
  v_id    uuid;
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;
  -- R7: 출제자만 대회를 개최할 수 있다
  if qz_my_role() is distinct from 'setter' then
    return qz_blocked('출제자만 대회를 개최할 수 있음');
  end if;
  if char_length(v_title) < 1 or char_length(v_title) > 100 then
    return qz_blocked('대회 이름은 1~100자여야 함');
  end if;
  if p_starts_at is null or p_ends_at is null then
    return qz_blocked('시작 시각과 종료 시각이 필요함');
  end if;
  -- R12: 시작 시각은 지금 이후여야 한다. now()만 쓴다(R25).
  if p_starts_at <= now() then
    return qz_blocked('시작 시각은 지금 이후여야 함');
  end if;
  -- R13: 대회 길이는 6분 이상 24시간 이하
  if p_ends_at < p_starts_at + interval '6 minutes' then
    return qz_blocked('대회 길이는 6분 이상이어야 함');
  end if;
  if p_ends_at > p_starts_at + interval '24 hours' then
    return qz_blocked('대회 길이는 24시간 이하여야 함');
  end if;

  insert into qz_contests (setter_id, title, starts_at, ends_at)
  values (v_uid, v_title, p_starts_at, p_ends_at)
  returning id into v_id;

  return jsonb_build_object('ok', true, 'result', '저장됨', 'contest_id', v_id);
end;
$$;


-- =============================================================================
-- 3. 쓰기 함수 - 자료와 문항
-- =============================================================================

-- 3.1 자료 저장  [R8, R16, S4]
create or replace function qz_save_source(p_contest_id uuid, p_source_text text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_why text := qz_assert_before_start(p_contest_id);
  v_src text := coalesce(p_source_text, '');
begin
  if v_why is not null then
    return qz_blocked(v_why);
  end if;
  if char_length(v_src) > 20000 then
    return qz_blocked('자료는 20000자 이하여야 함');
  end if;

  insert into qz_contest_sources (contest_id, source_text, updated_at)
  values (p_contest_id, v_src, now())
  on conflict (contest_id)
  do update set source_text = excluded.source_text, updated_at = now();

  return qz_ok('저장됨');
end;
$$;


-- 3.2 문항 저장 (초안으로)  [R8, R10, R16, S4]
--   p_source_text가 비어 있지 않으면 자료도 함께 저장한다. [DESIGN 5.9절]
--   까닭: 공고 2.6.10항의 채점 흐름에는 자료 저장 단계가 없다. 채점 프로그램은
--         source-save를 누르지 않을 수 있다. 자료가 없으면 근거 문장 검사(R52)가
--         실패해 승인→응시→제출→순위표가 모두 막힌다.
create or replace function qz_save_question(
  p_contest_id      uuid,
  p_body            text,
  p_choices         text[],
  p_correct_choice  int,
  p_criterion       text   default null,
  p_evidence        text   default null,
  p_evidence_source text   default null,
  p_source_text     text   default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_why  text := qz_assert_before_start(p_contest_id);
  v_body text := btrim(coalesce(p_body, ''));
  v_id   uuid;
  i      int;
begin
  if v_why is not null then
    return qz_blocked(v_why);
  end if;
  if char_length(v_body) < 1 or char_length(v_body) > 1000 then
    return qz_blocked('본문은 1~1000자여야 함');
  end if;
  if p_choices is null or array_length(p_choices, 1) is distinct from 4 then
    return qz_blocked('선택지는 4개여야 함');
  end if;
  for i in 1..4 loop
    if char_length(btrim(coalesce(p_choices[i], ''))) not between 1 and 200 then
      return qz_blocked('선택지는 각각 1~200자여야 함');
    end if;
  end loop;
  if p_correct_choice is null or p_correct_choice not between 1 and 4 then
    return qz_blocked('정답은 1~4 중 하나여야 함');
  end if;
  if char_length(coalesce(p_criterion, '')) > 300
     or char_length(coalesce(p_evidence, '')) > 500
     or char_length(coalesce(p_evidence_source, '')) > 300 then
    return qz_blocked('판단 기준·근거·출처의 길이가 상한을 넘음');
  end if;

  -- DESIGN 5.9절: 자료를 함께 저장한다
  if p_source_text is not null and btrim(p_source_text) <> '' then
    if char_length(p_source_text) > 20000 then
      return qz_blocked('자료는 20000자 이하여야 함');
    end if;
    insert into qz_contest_sources (contest_id, source_text, updated_at)
    values (p_contest_id, p_source_text, now())
    on conflict (contest_id)
    do update set source_text = excluded.source_text, updated_at = now();
  end if;

  -- R10: 저장하면 초안이 된다. approved의 기본값이 false다.
  insert into qz_questions
    (contest_id, body, choices, correct_choice, criterion, evidence, evidence_source)
  values
    (p_contest_id, v_body, p_choices, p_correct_choice,
     nullif(btrim(coalesce(p_criterion, '')), ''),
     nullif(btrim(coalesce(p_evidence, '')), ''),
     nullif(btrim(coalesce(p_evidence_source, '')), ''))
  returning id into v_id;

  return jsonb_build_object('ok', true, 'result', '저장됨', 'question_id', v_id);
end;
$$;


-- 3.3 초안 수정  [R8, R16]
create or replace function qz_update_question(
  p_question_id     uuid,
  p_body            text,
  p_choices         text[],
  p_correct_choice  int,
  p_criterion       text default null,
  p_evidence        text default null,
  p_evidence_source text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contest  uuid;
  v_approved boolean;
  v_why      text;
  v_body     text := btrim(coalesce(p_body, ''));
  i          int;
begin
  select contest_id, approved into v_contest, v_approved
  from qz_questions where id = p_question_id;
  if v_contest is null then
    return qz_blocked('문항이 없음');
  end if;

  v_why := qz_assert_before_start(v_contest);
  if v_why is not null then
    return qz_blocked(v_why);
  end if;
  -- 승인된 문항은 고치지 않는다. 고치려면 먼저 승인을 취소한다.
  if v_approved then
    return qz_blocked('승인된 문항은 고칠 수 없음. 승인을 먼저 취소해야 함');
  end if;

  if char_length(v_body) < 1 or char_length(v_body) > 1000 then
    return qz_blocked('본문은 1~1000자여야 함');
  end if;
  if p_choices is null or array_length(p_choices, 1) is distinct from 4 then
    return qz_blocked('선택지는 4개여야 함');
  end if;
  for i in 1..4 loop
    if char_length(btrim(coalesce(p_choices[i], ''))) not between 1 and 200 then
      return qz_blocked('선택지는 각각 1~200자여야 함');
    end if;
  end loop;
  if p_correct_choice is null or p_correct_choice not between 1 and 4 then
    return qz_blocked('정답은 1~4 중 하나여야 함');
  end if;

  update qz_questions set
    body            = v_body,
    choices         = p_choices,
    correct_choice  = p_correct_choice,
    criterion       = nullif(btrim(coalesce(p_criterion, '')), ''),
    evidence        = nullif(btrim(coalesce(p_evidence, '')), ''),
    evidence_source = nullif(btrim(coalesce(p_evidence_source, '')), '')
  where id = p_question_id;

  return qz_ok('저장됨');
end;
$$;


-- 3.4 초안 삭제  [R8, R16]
create or replace function qz_delete_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contest uuid;
  v_why     text;
begin
  select contest_id into v_contest from qz_questions where id = p_question_id;
  if v_contest is null then
    return qz_blocked('문항이 없음');
  end if;

  v_why := qz_assert_before_start(v_contest);
  if v_why is not null then
    return qz_blocked(v_why);
  end if;

  delete from qz_questions where id = p_question_id;
  return qz_ok('삭제됨');
end;
$$;


-- =============================================================================
-- 4. 쓰기 함수 - 승인
-- =============================================================================

-- 4.1 초안 승인  [R8, R15, R16, R51~R55]
--   승인 검사 4가지를 이 함수 안에서 한다.
--   까닭: 화면에서만 검사하면 직접 요청으로 승인할 수 있다. 공고 3.1.1항의
--         허점 점검이 바로 이런 경로를 본다.
create or replace function qz_approve_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contest     uuid;
  v_body        text;
  v_choices     text[];
  v_criterion   text;
  v_evidence    text;
  v_ev_source   text;
  v_approved    boolean;
  v_why         text;
  v_source      text;
  v_haystack    text;
  v_distinct    int;
begin
  select contest_id, body, choices, criterion, evidence, evidence_source, approved
    into v_contest, v_body, v_choices, v_criterion, v_evidence, v_ev_source, v_approved
  from qz_questions where id = p_question_id;

  if v_contest is null then
    return qz_blocked('문항이 없음');
  end if;

  v_why := qz_assert_before_start(v_contest);
  if v_why is not null then
    return qz_blocked(v_why);
  end if;

  if v_approved then
    return qz_blocked('이미 승인된 문항임');
  end if;

  -- 승인 개수 상한은 두지 않는다.
  --   공고 2.2절 3번 하위3은 「승인한 문항 수가 5개 이상 20개 이하일 때만 응시를
  --   시작할 수 있음」이다(R15). 제한하는 것은 응시 시작이고 승인이 아니다.
  --   여기서 21번째 승인을 막으면 공고에 없는 제한을 더하는 것이 된다.
  --   20개 초과 검사는 qz_start_attempt에만 둔다. report/evidence/EVIDENCE.md 사례 2.

  -- ---------------------------------------------------------------------------
  -- 검사 1 [R51] 최상급 표현이 있으면 판단 기준이 있어야 한다.
  --   본문뿐 아니라 선택지도 본다. 공고는 「최상급 표현이 든 문항」이라고 하며
  --   선택지도 문항의 일부다. 본문만 보면 선택지에 숨긴 문항이 통과한다.
  -- ---------------------------------------------------------------------------
  v_haystack := coalesce(v_body, '') || ' ' || coalesce(array_to_string(v_choices, ' '), '');
  if exists (
    select 1
    from unnest(array['가장', '최초', '최고', '제일', '최대', '최소']) as w
    where position(w in v_haystack) > 0
  ) then
    if coalesce(btrim(coalesce(v_criterion, '')), '') = '' then
      return qz_blocked('최상급 표현이 있으면 판단 기준을 적어야 함');
    end if;
  end if;

  -- ---------------------------------------------------------------------------
  -- 검사 2 [R52] 근거 문장이 저장된 자료에 그대로 있어야 한다.
  --   공백을 하나로 정리한 뒤 비교한다(qz_norm).
  -- ---------------------------------------------------------------------------
  if coalesce(btrim(coalesce(v_evidence, '')), '') = '' then
    return qz_blocked('근거 문장을 적어야 함');
  end if;

  select source_text into v_source
  from qz_contest_sources where contest_id = v_contest;

  if v_source is null or btrim(v_source) = '' then
    return qz_blocked('대회의 자료가 저장되지 않아 근거 문장을 확인할 수 없음');
  end if;
  if position(qz_norm(v_evidence) in qz_norm(v_source)) = 0 then
    return qz_blocked('근거 문장이 자료에 없음');
  end if;

  -- ---------------------------------------------------------------------------
  -- 검사 3 [R53] 근거의 출처가 있어야 한다.
  -- ---------------------------------------------------------------------------
  if coalesce(btrim(coalesce(v_ev_source, '')), '') = '' then
    return qz_blocked('근거의 출처를 적어야 함');
  end if;

  -- ---------------------------------------------------------------------------
  -- 검사 4 [R54] 선택지 4개가 서로 달라야 한다.
  --   앞뒤 공백을 제거하고 대소문자를 무시해 비교한다.
  --   까닭: 「Seoul」과 「seoul」은 응시자에게 같은 선택지로 읽힌다.
  -- ---------------------------------------------------------------------------
  select count(distinct lower(qz_norm(c))) into v_distinct
  from unnest(v_choices) as c;
  if v_distinct <> 4 then
    return qz_blocked('선택지 4개는 서로 달라야 함');
  end if;

  update qz_questions set approved = true where id = p_question_id;
  return qz_ok('승인됨');
end;
$$;

comment on function qz_approve_question(uuid) is '승인 검사 4가지(R51~R55)를 함수 안에서 한다. 화면 검사만으로는 직접 요청을 막지 못한다.';


-- 4.2 승인 취소  [R8, R16]
--   표지는 question-unapprove를 쓴다. question-approve는 초안에만 붙인다(R60).
create or replace function qz_unapprove_question(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contest uuid;
  v_why     text;
begin
  select contest_id into v_contest from qz_questions where id = p_question_id;
  if v_contest is null then
    return qz_blocked('문항이 없음');
  end if;

  v_why := qz_assert_before_start(v_contest);
  if v_why is not null then
    return qz_blocked(v_why);
  end if;

  update qz_questions set approved = false where id = p_question_id;
  return qz_ok('승인 취소됨');
end;
$$;


-- =============================================================================
-- 5. 쓰기 함수 - 응시
-- =============================================================================

-- 5.1 응시 시작  [R6, R14, R15, R17, R18, R29]
--   검사를 모두 지나면 한 트랜잭션에서 섞은 순서를 정해 저장한다.
--   까닭(섞기를 시작 때 한 번만 하고 저장하는 이유):
--     - 조회할 때마다 섞으면 새로 고칠 때 순서가 바뀌어 R20(이어 풀기)을 어긴다.
--     - 응시자가 새로 고침을 반복해 쉬운 배치를 고르는 조작도 가능해진다.
--     - 제출된 보이는 자리 번호를 섞기 전 번호로 되돌릴 기준이 필요하다.
create or replace function qz_start_attempt(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid        uuid := auth.uid();
  v_starts     timestamptz;
  v_ends       timestamptz;
  v_approved_n int;
  v_order      uuid[];
  v_choice     jsonb := '{}'::jsonb;
  v_perm       jsonb;
  v_qid        uuid;
  v_id         uuid;
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;
  -- R6: 응시는 역할이 player인 사용자만 한다.
  --   공고 2.1절은 출제자에게 자기 대회 응시만 금지하지만, 역할 자체로 막는 편이
  --   검사 한 줄로 끝나고 출제자가 남의 대회 순위표에 섞이는 일도 없어진다.
  if qz_my_role() is distinct from 'player' then
    return qz_blocked('응시자만 응시할 수 있음');
  end if;

  select starts_at, ends_at into v_starts, v_ends
  from qz_contests where id = p_contest_id;
  if v_starts is null then
    return qz_blocked('대회가 없음');
  end if;

  -- R14: 시작 시각과 종료 시각 사이에만 응시를 시작할 수 있다. now()만 쓴다(R25).
  if now() < v_starts then
    return qz_blocked('대회가 시작되지 않았음');
  end if;
  if now() >= v_ends then
    return qz_blocked('대회가 끝났음');
  end if;

  -- R17, R18: 한 대회에 한 번만. 제출하지 않았어도 다시 응시할 수 없다.
  if exists (select 1 from qz_attempts where contest_id = p_contest_id and player_id = v_uid) then
    return qz_blocked('이미 응시했음');
  end if;

  -- R15: 승인 문항이 5개 이상 20개 이하일 때만 시작할 수 있다.
  select count(*) into v_approved_n
  from qz_questions where contest_id = p_contest_id and approved;
  if v_approved_n < 5 then
    return qz_blocked('승인 문항이 5개 이상이어야 함');
  end if;
  if v_approved_n > 20 then
    return qz_blocked('승인 문항이 20개 이하여야 함');
  end if;

  -- R29: 문항 순서를 섞는다
  select array_agg(id order by random()) into v_order
  from qz_questions where contest_id = p_contest_id and approved;

  -- R29: 문항마다 선택지 자리 순서를 섞는다
  --   한 문항씩 따로 질의해 섞는다. 한 질의 안에서 상관없는 부질의로 섞으면
  --   PostgreSQL이 한 번만 계산해 모든 문항이 같은 순서가 될 수 있다.
  foreach v_qid in array v_order loop
    select jsonb_agg(n order by random()) into v_perm
    from generate_series(1, 4) as n;
    v_choice := v_choice || jsonb_build_object(v_qid::text, v_perm);
  end loop;

  insert into qz_attempts (contest_id, player_id, started_at, question_order, choice_order)
  values (p_contest_id, v_uid, now(), v_order, v_choice)
  returning id into v_id;

  return jsonb_build_object(
    'ok', true,
    'result', '응시 시작됨',
    'attempt_id', v_id
  );
exception
  when unique_violation then
    -- R17: 동시에 두 요청이 와도 유일 제약이 두 번째를 반드시 실패시킨다
    return qz_blocked('이미 응시했음');
end;
$$;

comment on function qz_start_attempt(uuid) is '응시 시작. 섞은 순서를 저장해 이어 풀기(R20)와 번호 환원을 함께 해결한다.';


-- 5.2 답 임시 저장  [R19, R20]
--   DESIGN 4.1절 목록에 없던 함수다. docs/TEST-PLAN.md의 R20 기대("이어 풀 때 고른 답 유지")를
--   채우려면 제출 전에도 답을 저장할 곳이 필요해 더했다. DESIGN에도 반영해야 한다.
--   제출한 뒤에는 저장할 수 없다(R19).
create or replace function qz_save_answer(
  p_attempt_id  uuid,
  p_question_id uuid,
  p_display     int      -- 보이는 자리 번호 1~4
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid       uuid := auth.uid();
  v_player    uuid;
  v_submitted timestamptz;
  v_order     uuid[];
  v_choice    jsonb;
  v_original  int;
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;

  select player_id, submitted_at, question_order, choice_order
    into v_player, v_submitted, v_order, v_choice
  from qz_attempts where id = p_attempt_id;

  if v_player is null then
    return qz_blocked('응시가 없음');
  end if;
  if v_player <> v_uid then
    return qz_blocked('남의 응시임');
  end if;
  -- R19: 제출한 답안은 고칠 수 없다
  if v_submitted is not null then
    return qz_blocked('이미 냈음');
  end if;
  -- 그 응시의 문항에만 답할 수 있다
  if not (p_question_id = any (v_order)) then
    return qz_blocked('이 응시의 문항이 아님');
  end if;
  if p_display is null or p_display not between 1 and 4 then
    return qz_blocked('선택지는 1~4 중 하나여야 함');
  end if;

  -- 보이는 자리 번호를 섞기 전 번호로 되돌린다(공고 2.7.3항)
  v_original := (v_choice -> p_question_id::text ->> (p_display - 1))::int;
  if v_original is null or v_original not between 1 and 4 then
    return qz_blocked('선택지 순서를 되돌릴 수 없음');
  end if;

  insert into qz_responses (attempt_id, question_id, choice)
  values (p_attempt_id, p_question_id, v_original)
  on conflict (attempt_id, question_id)
  do update set choice = excluded.choice;

  return qz_ok('저장됨');
end;
$$;


-- 5.3 화면 이탈 기록  [R30, R31]
--   세는 쪽은 브라우저다(visibilitychange + blur, 한 번 벗어난 것은 한 번만).
--   서버는 제출 전에만 센다.
--   까닭: 제출 뒤 화면을 떠나는 것은 정상 동작이고, 이를 세면 성실히 제출한 사람의
--         횟수가 올라간다. 횟수는 출제자의 판단 근거이므로 부풀면 안 된다.
create or replace function qz_record_leave(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid   uuid := auth.uid();
  v_count int;
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;

  update qz_attempts
     set leave_count = leave_count + 1
   where id = p_attempt_id
     and player_id = v_uid
     and submitted_at is null
  returning leave_count into v_count;

  if v_count is null then
    -- 남의 응시이거나 이미 제출했거나 응시가 없다. 이탈 기록은 조용히 넘긴다.
    return jsonb_build_object('ok', false, 'leave_count', null);
  end if;

  return jsonb_build_object('ok', true, 'leave_count', v_count);
end;
$$;


-- 5.4 답안 제출  [R19, R21~R26]
--   p_answers: {"<question_id>": <보이는 자리 번호 1~4>, ...}  (비워도 됨)
create or replace function qz_submit_answers(p_attempt_id uuid, p_answers jsonb default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid       uuid := auth.uid();
  v_player    uuid;
  v_started   timestamptz;
  v_submitted timestamptz;
  v_order     uuid[];
  v_choice    jsonb;
  v_now       timestamptz;
  v_late      boolean;
  v_score     int;
  v_key       text;
  v_val       text;
  v_display   int;
  v_original  int;
begin
  if v_uid is null then
    return qz_blocked('로그인이 필요함');
  end if;

  select player_id, started_at, submitted_at, question_order, choice_order
    into v_player, v_started, v_submitted, v_order, v_choice
  from qz_attempts where id = p_attempt_id;

  if v_player is null then
    return qz_blocked('응시가 없음');
  end if;
  if v_player <> v_uid then
    return qz_blocked('남의 응시임');
  end if;
  -- R19: 제출한 답안은 고칠 수 없다
  if v_submitted is not null then
    return qz_blocked('이미 냈음');
  end if;

  -- 함께 보낸 답을 저장한다
  if p_answers is not null and jsonb_typeof(p_answers) = 'object' then
    for v_key, v_val in select key, value from jsonb_each_text(p_answers) loop
      -- 그 응시의 문항에만 답할 수 있다
      if not (v_key::uuid = any (v_order)) then
        return qz_blocked('이 응시의 문항이 아님');
      end if;
      v_display := v_val::int;
      if v_display is null or v_display not between 1 and 4 then
        return qz_blocked('선택지는 1~4 중 하나여야 함');
      end if;
      -- 보이는 자리 번호를 섞기 전 번호로 되돌린다
      v_original := (v_choice -> v_key ->> (v_display - 1))::int;
      if v_original is null or v_original not between 1 and 4 then
        return qz_blocked('선택지 순서를 되돌릴 수 없음');
      end if;

      insert into qz_responses (attempt_id, question_id, choice)
      values (p_attempt_id, v_key::uuid, v_original)
      on conflict (attempt_id, question_id)
      do update set choice = excluded.choice;
    end loop;
  end if;

  -- R21, R25: 제한 시간은 5분이고 판정은 서버 시각으로 한다.
  --   브라우저 타이머는 안내용일 뿐이다. 타이머를 멈추거나 시계를 조작해도 결과가 바뀌지 않는다.
  v_now  := now();
  v_late := v_now > v_started + interval '5 minutes';

  if v_late then
    -- R22: 지각 제출은 0점
    v_score := 0;
  else
    -- R26: 점수는 맞힌 문항 수
    select count(*)::int into v_score
    from qz_responses r
    join qz_questions q on q.id = r.question_id
    where r.attempt_id = p_attempt_id
      and r.choice = q.correct_choice;
  end if;

  update qz_attempts
     set submitted_at = v_now,
         late         = v_late,
         score        = v_score
   where id = p_attempt_id;

  -- R23: 지각도 접수하되 result에 「지각」을 보여 준다(공고 2.6.6항)
  --   R24: 종료 시각이 지나도 제한 시간 안이면 제출할 수 있으므로 ends_at을 조건에 넣지 않는다.
  if v_late then
    return jsonb_build_object('ok', true, 'result', '지각: 제한 시간이 지나 0점임',
                              'score', v_score, 'late', true);
  else
    return jsonb_build_object('ok', true, 'result', '제출: 접수되었음',
                              'score', v_score, 'late', false);
  end if;
end;
$$;

comment on function qz_submit_answers(uuid, jsonb) is '제출과 채점. 지각 판정은 서버 시각으로 한다(R21~R25). ends_at을 조건에 넣지 않는다(R24).';


-- =============================================================================
-- 6. 읽기 함수 (선별해 전송)  [강의 7장 방식]
--
--   응시자와 외부인에게는 qz_questions·qz_contest_sources select 권한이 없다.
--   그래서 함수가 소유자 권한으로 읽어 **정답 열을 떼고** 돌려준다.
--   "안 주는 것"을 설계 단계에서 못 박는다. 화면에서 가리는 것이 아니라 응답에
--   담지 않는 것이 규칙을 지키는 방법이다. 응답에 담으면 개발자 도구로 그대로 보인다.
-- =============================================================================

-- 6.1 대회 요약  [R11, R15]
--   외부인도 실행한다. 승인 문항 "수"는 비밀이 아니다. 문항·정답·자료는 주지 않는다.
create or replace function qz_contest_summary(p_contest_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'contest_id',     c.id,
    'title',          c.title,
    'starts_at',      c.starts_at,
    'ends_at',        c.ends_at,
    'reveal_at',      c.ends_at + interval '5 minutes',
    'approved_count', (select count(*) from qz_questions q
                       where q.contest_id = c.id and q.approved),
    'server_now',     now()
  )
  from qz_contests c
  where c.id = p_contest_id;
$$;

comment on function qz_contest_summary(uuid) is '대회 요약. 문항·정답·자료는 주지 않는다. 외부인도 실행한다(R3).';


-- 6.2 내 응시 가져오기  [R20, R29, R34]
--   이미 응시가 있으면 그 응시를 돌려준다. 그래서 새로 고침·재진입에 같은 응시를
--   이어 풀게 된다(R20). 새 응시를 만드는 경로는 qz_start_attempt뿐이다.
--   **correct_choice는 어떤 경우에도 담지 않는다**(정답 공개 시각과 무관).
create or replace function qz_get_attempt(p_contest_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid        uuid := auth.uid();
  v_id         uuid;
  v_started    timestamptz;
  v_submitted  timestamptz;
  v_late       boolean;
  v_leaves     int;
  v_order      uuid[];
  v_choice     jsonb;
  v_questions  jsonb := '[]'::jsonb;
  v_perm       jsonb;
  v_qid        uuid;
  v_body       text;
  v_choices    text[];
  v_ch         jsonb;
  v_orig       int;
  v_my_orig    int;
  v_my_display int;
  i            int;
  d            int;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'result', '막힘: 로그인이 필요함');
  end if;

  select a.id, a.started_at, a.submitted_at, a.late, a.leave_count,
         a.question_order, a.choice_order
    into v_id, v_started, v_submitted, v_late, v_leaves, v_order, v_choice
  from qz_attempts a
  where a.contest_id = p_contest_id and a.player_id = v_uid;

  if v_id is null then
    -- 아직 응시하지 않았다. 막힘이 아니다.
    return jsonb_build_object('ok', true, 'attempt', null);
  end if;

  for i in 1..coalesce(array_length(v_order, 1), 0) loop
    v_qid := v_order[i];

    select q.body, q.choices into v_body, v_choices
    from qz_questions q where q.id = v_qid;

    v_perm := v_choice -> v_qid::text;
    v_ch   := '[]'::jsonb;

    -- 보이는 자리 순서대로 선택지 글을 넣는다(R29)
    for d in 1..4 loop
      v_orig := (v_perm ->> (d - 1))::int;
      v_ch := v_ch || jsonb_build_array(
        jsonb_build_object('display', d, 'text', v_choices[v_orig])
      );
    end loop;

    -- 내가 고른 답을 보이는 자리 번호로 되돌린다
    select r.choice into v_my_orig
    from qz_responses r
    where r.attempt_id = v_id and r.question_id = v_qid;

    v_my_display := null;
    if v_my_orig is not null then
      for d in 1..4 loop
        if (v_perm ->> (d - 1))::int = v_my_orig then
          v_my_display := d;
        end if;
      end loop;
    end if;

    v_questions := v_questions || jsonb_build_array(
      jsonb_build_object(
        'question_id', v_qid,
        'body',        v_body,
        'choices',     v_ch,        -- 보이는 순서. 정답 표시는 없다.
        'my_display',  v_my_display
      )
    );
  end loop;

  return jsonb_build_object(
    'ok', true,
    'attempt', jsonb_build_object(
      'attempt_id',   v_id,
      'started_at',   v_started,
      -- R21: 제한 시간 5분. 화면의 남은 시간은 이 값을 기준으로 센다(안내용).
      'deadline_at',  v_started + interval '5 minutes',
      'submitted_at', v_submitted,
      'late',         v_late,
      'leave_count',  v_leaves,     -- R33: 응시자에게 자기 횟수를 보여 준다
      'server_now',   now(),
      'questions',    v_questions
    )
  );
end;
$$;

comment on function qz_get_attempt(uuid) is '내 응시와 문항(섞인 순서). correct_choice는 담지 않는다(R34).';


-- 6.3 내 답안  [R35, R36, R37]
--   정답 공개 시각 전에는 정답과 맞고 틀림을 **응답에 담지 않는다**(R36).
--   점수는 제출 직후부터 준다(R35).
create or replace function qz_my_answers(p_contest_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid        uuid := auth.uid();
  v_id         uuid;
  v_submitted  timestamptz;
  v_late       boolean;
  v_score      int;
  v_order      uuid[];
  v_choice     jsonb;
  v_reveal     timestamptz;
  v_revealed   boolean;
  v_rows       jsonb := '[]'::jsonb;
  v_perm       jsonb;
  v_qid        uuid;
  v_body       text;
  v_choices    text[];
  v_correct    int;
  v_my_orig    int;
  v_my_display int;
  v_co_display int;
  v_row        jsonb;
  i            int;
  d            int;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'result', '막힘: 로그인이 필요함');
  end if;

  select a.id, a.submitted_at, a.late, a.score, a.question_order, a.choice_order
    into v_id, v_submitted, v_late, v_score, v_order, v_choice
  from qz_attempts a
  where a.contest_id = p_contest_id and a.player_id = v_uid;

  if v_id is null then
    return jsonb_build_object('ok', true, 'attempt', null);
  end if;

  -- R34: 정답 공개 시각 = 종료 시각 + 5분. 판단은 이 한 곳에서 한다.
  v_reveal   := qz_reveal_at(p_contest_id);
  v_revealed := now() >= v_reveal;

  for i in 1..coalesce(array_length(v_order, 1), 0) loop
    v_qid := v_order[i];

    select q.body, q.choices, q.correct_choice
      into v_body, v_choices, v_correct
    from qz_questions q where q.id = v_qid;

    v_perm := v_choice -> v_qid::text;

    select r.choice into v_my_orig
    from qz_responses r
    where r.attempt_id = v_id and r.question_id = v_qid;

    v_my_display := null;
    v_co_display := null;
    for d in 1..4 loop
      if v_my_orig is not null and (v_perm ->> (d - 1))::int = v_my_orig then
        v_my_display := d;
      end if;
      if (v_perm ->> (d - 1))::int = v_correct then
        v_co_display := d;
      end if;
    end loop;

    -- 공개 전에 담는 것: 문항 본문과 내가 고른 선택지뿐.
    -- 정답 번호·정답 글·맞고 틀림은 담지 않는다(R36).
    v_row := jsonb_build_object(
      'question_id', v_qid,
      'body',        v_body,
      'my_display',  v_my_display,
      'my_text',     case when v_my_orig is null then null else v_choices[v_my_orig] end
    );

    if v_revealed then
      -- R37: 공개 시각이 지나면 자기 답안과 정답을 함께 본다
      v_row := v_row || jsonb_build_object(
        'correct_display', v_co_display,
        'correct_text',    v_choices[v_correct],
        'is_correct',      (v_my_orig is not null and v_my_orig = v_correct)
      );
    end if;

    v_rows := v_rows || jsonb_build_array(v_row);
  end loop;

  return jsonb_build_object(
    'ok', true,
    'attempt', jsonb_build_object(
      'attempt_id',   v_id,
      'submitted_at', v_submitted,
      'late',         v_late,
      'score',        v_score,      -- R35: 제출 직후부터 보인다
      'reveal_at',    v_reveal,
      'revealed',     v_revealed,
      'server_now',   now(),
      'rows',         v_rows
    )
  );
end;
$$;

comment on function qz_my_answers(uuid) is '내 답안. 공개 시각 전에는 정답·정오를 응답에 담지 않는다(R36).';


-- 6.4 순위표  [R27, R28, R40~R44]
--   외부인도 실행한다(R44). 이메일과 user_id는 select 목록에 넣지 않는다(R42, S3).
--   rank()를 쓴다. 같은 점수·같은 초면 같은 순위이고 다음 순위는 인원만큼 건너뛴다(R43).
--   dense_rank()는 1, 1, 2가 되어 공고의 「순위 1, 1, 3」 규칙을 어긴다.
--   정렬 기준에도 floor를 쓴 초 단위 값을 넣는다. 밀리초로 정렬하면 화면에 같은 초로
--   보이는 두 사람의 순위가 갈려 R43과 어긋난다.
create or replace function qz_leaderboard(p_contest_id uuid)
returns table (
  rank_no      int,
  player_name  text,
  player_score int,
  elapsed_sec  int
)
language sql
stable
security definer
set search_path = public
as $$
  select
    (rank() over (
      order by a.score desc,
               floor(extract(epoch from (a.submitted_at - a.started_at))) asc
    ))::int,
    p.display_name,
    a.score,
    floor(extract(epoch from (a.submitted_at - a.started_at)))::int
  from qz_attempts a
  join qz_profiles p on p.user_id = a.player_id
  where a.contest_id = p_contest_id
    -- R40: 제한 시간 안에 제출한 응시만. 지각과 미제출은 제외한다.
    and a.submitted_at is not null
    and a.late = false
  order by 1, 2;
$$;

comment on function qz_leaderboard(uuid) is '순위표. 순위·이름·점수·걸린 시간만 준다(R41). 이메일은 담지 않는다(R42).';


-- 6.5 출제자의 응시 목록  [R32, R38]
--   그 대회 출제자에게만 준다. 답안 내용은 주지 않는다.
--   소유자가 아니면 한 행도 나오지 않는다.
create or replace function qz_contest_attempts(p_contest_id uuid)
returns table (
  player_name  text,
  player_score int,
  is_late      boolean,
  submitted    timestamptz,
  leaves       int
)
language sql
stable
security definer
set search_path = public
as $$
  select p.display_name, a.score, a.late, a.submitted_at, a.leave_count
  from qz_attempts a
  join qz_profiles p on p.user_id = a.player_id
  where a.contest_id = p_contest_id
    and exists (
      select 1 from qz_contests c
      where c.id = p_contest_id and c.setter_id = auth.uid()
    )
  order by p.display_name;
$$;

comment on function qz_contest_attempts(uuid) is '출제자가 보는 응시 목록. leave-count를 준다(R32). 답안 내용은 주지 않는다.';


-- =============================================================================
-- 7. AI 호출 상한  [S5]
--   까닭: 호출 횟수를 메모리에 세면 Vercel의 여러 서버 인스턴스에서 우회된다.
--         DB에 기록해야 정확하다.
--   통과하면 호출 기록을 남긴다. 서버 액션은 이 함수가 ok를 줄 때만 오픈라우터를 부른다.
-- =============================================================================

create or replace function qz_ai_quota(p_contest_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid     uuid := auth.uid();
  v_why     text := qz_assert_before_start(p_contest_id);
  v_total   int;
  v_minute  int;
begin
  -- 로그인·소유자·시작 전 검사를 한 번에 지난다(R8, R16)
  if v_why is not null then
    return jsonb_build_object('ok', false, 'result', '실패: ' || v_why);
  end if;
  if qz_my_role() is distinct from 'setter' then
    return jsonb_build_object('ok', false, 'result', '실패: 출제자만 쓸 수 있음');
  end if;

  -- 대회당 총 30회
  select count(*) into v_total
  from qz_ai_calls where contest_id = p_contest_id;
  if v_total >= 30 then
    return jsonb_build_object('ok', false,
      'result', '실패: 이 대회의 AI 초안 호출 상한(30회)을 넘었음. 손으로 넣는 칸을 쓰십시오');
  end if;

  -- 한 사용자당 분당 3회
  select count(*) into v_minute
  from qz_ai_calls
  where user_id = v_uid and called_at > now() - interval '1 minute';
  if v_minute >= 3 then
    return jsonb_build_object('ok', false,
      'result', '실패: 잠시 뒤에 다시 누르십시오(분당 3회). 손으로 넣는 칸을 쓰십시오');
  end if;

  insert into qz_ai_calls (contest_id, user_id) values (p_contest_id, v_uid);

  return jsonb_build_object('ok', true, 'used_total', v_total + 1);
end;
$$;

comment on function qz_ai_quota(uuid) is 'AI 초안 호출 상한. 통과하면 기록을 남긴다(S5). 실패는 result에 「실패」로 알린다(R50).';


-- =============================================================================
-- 8. 함수 실행 권한
--   public은 모든 역할을 포함한다. 함수를 만들면 기본적으로 누구나 실행할 수 있으므로
--   먼저 거두고 필요한 역할에만 준다.
--   anon에게 주는 것은 순위표와 대회 요약뿐이다. 외부인이 할 수 있는 일은
--   공고 2.1절의 3가지뿐이다(R3).
--
--   보조 함수(qz_norm, qz_blocked, qz_ok, qz_reveal_at, qz_my_role,
--   qz_assert_before_start)에는 실행 권한을 주지 않는다. security definer 함수 안에서
--   부르는 것은 소유자 권한으로 실행되므로 권한이 필요하지 않다.
-- =============================================================================

-- 이 Supabase 프로젝트에는 강의 6장·8장에서 만든 다른 함수가 함께 있을 수 있다.
-- 그래서 `all functions in schema public`으로 한꺼번에 거두지 않고, 이름이 qz_로
-- 시작하는 함수에만 적용한다. 다른 프로젝트를 망가뜨리지 않기 위한 것이다.
do $do$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname like 'qz!_%' escape '!'
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
  end loop;
end
$do$;

-- 외부인도 실행한다 (R3, R44)
grant execute on function qz_leaderboard(uuid)                                        to anon, authenticated;
grant execute on function qz_contest_summary(uuid)                                    to anon, authenticated;

-- 로그인한 사용자만
grant execute on function qz_register(text, text)                                     to authenticated;
grant execute on function qz_create_contest(text, timestamptz, timestamptz)           to authenticated;
grant execute on function qz_save_source(uuid, text)                                  to authenticated;
grant execute on function qz_save_question(uuid, text, text[], int, text, text, text, text) to authenticated;
grant execute on function qz_update_question(uuid, text, text[], int, text, text, text)     to authenticated;
grant execute on function qz_delete_question(uuid)                                    to authenticated;
grant execute on function qz_approve_question(uuid)                                   to authenticated;
grant execute on function qz_unapprove_question(uuid)                                 to authenticated;
grant execute on function qz_start_attempt(uuid)                                      to authenticated;
grant execute on function qz_save_answer(uuid, uuid, int)                             to authenticated;
grant execute on function qz_record_leave(uuid)                                       to authenticated;
grant execute on function qz_submit_answers(uuid, jsonb)                              to authenticated;
grant execute on function qz_get_attempt(uuid)                                        to authenticated;
grant execute on function qz_my_answers(uuid)                                         to authenticated;
grant execute on function qz_contest_attempts(uuid)                                   to authenticated;
grant execute on function qz_ai_quota(uuid)                                           to authenticated;


-- =============================================================================
-- 9. 적용 뒤 점검 (읽기만 한다. 결과를 보고서 증거로 쓸 수 있다)
-- =============================================================================

-- 9.1 모든 함수에 security definer 와 search_path 가 있는가
--   기대: prosecdef가 모두 true이고 search_path가 모두 'search_path=public'
--         (qz_norm, qz_blocked, qz_ok는 테이블을 읽지 않는 순수 함수라 definer가 아니다)
select p.proname               as function_name,
       p.prosecdef            as security_definer,
       array_to_string(p.proconfig, ',') as settings
from pg_proc p
where p.pronamespace = 'public'::regnamespace
  and p.proname like 'qz!_%' escape '!'
order by p.proname;

-- 9.2 어떤 역할이 어떤 함수를 실행할 수 있는가
--   기대: anon은 qz_leaderboard, qz_contest_summary 둘뿐
select r.routine_name, r.grantee, r.privilege_type
from information_schema.routine_privileges r
where r.routine_schema = 'public'
  and r.routine_name like 'qz!_%' escape '!'
  and r.grantee in ('anon', 'authenticated', 'PUBLIC')
order by r.grantee, r.routine_name;

-- 9.3 함수 개수
--   기대: 보조 6개 + 쓰기 12개 + 읽기 5개 + 상한 1개 = 24개
select count(*) as qz_function_count
from pg_proc
where pronamespace = 'public'::regnamespace
  and proname like 'qz!_%' escape '!';
