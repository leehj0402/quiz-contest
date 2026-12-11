-- =============================================================================
-- 공고 2.7.2항의 마감 판 DB 정의, Supabase MCP로 내보냄
-- 내보낸 날짜: 2026-12-12 (한국 시각)
--
-- 내보낸 것: public 스키마에서 이름이 qz_ 로 시작하는 것만.
--   테이블과 열, 제약, 인덱스, RLS 켜기, 정책, 테이블 권한, 시퀀스 권한,
--   함수와 함수 실행 권한.
-- 같은 데이터베이스에 다른 과제의 tf_ 테이블이 있으나 이 과제와 무관해 넣지 않았다.
--
-- 내보낸 방법: Supabase MCP의 execute_sql 로 pg_class, pg_attribute, pg_attrdef,
--   pg_constraint, pg_indexes, pg_policies, information_schema.role_table_grants,
--   pg_proc(pg_get_functiondef), pg_get_constraintdef 를 조회해 DDL로 만들었다.
--
-- 맨 끝 10절의 점검 질의만 손으로 적은 것이고, 내보낸 것이 아니다.
--   (까닭을 적은 주석이 붙은 판은 이 파일의 이전 커밋에 있다. 함수의 주석 붙은
--    원본은 db/functions.sql 에 있다.)
-- =============================================================================


-- =============================================================================
-- 1. 테이블과 열
-- =============================================================================

create table public.qz_profiles (
  user_id uuid not null,
  display_name text not null,
  role text not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_contests (
  id uuid default gen_random_uuid() not null,
  setter_id uuid not null,
  title text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_contest_sources (
  contest_id uuid not null,
  source_text text not null,
  updated_at timestamp with time zone default now() not null
);

create table public.qz_questions (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  body text not null,
  choices text[] not null,
  correct_choice integer not null,
  approved boolean default false not null,
  criterion text,
  evidence text,
  evidence_source text,
  created_at timestamp with time zone default now() not null
);

create table public.qz_attempts (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  player_id uuid not null,
  started_at timestamp with time zone default now() not null,
  submitted_at timestamp with time zone,
  score integer,
  late boolean default false not null,
  leave_count integer default 0 not null,
  question_order uuid[] not null,
  choice_order jsonb not null
);

create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice integer not null
);

-- id 는 identity 열이다(pg_attribute.attidentity = 'a', generated always).
-- 이 선언이 시퀀스 public.qz_ai_calls_id_seq 를 함께 만든다. 7절에서 그 권한을 거둔다.
create table public.qz_ai_calls (
  id bigint generated always as identity not null,
  contest_id uuid not null,
  user_id uuid not null,
  called_at timestamp with time zone default now() not null
);


-- =============================================================================
-- 2. 제약 (기본키, 고유, 외래키, 검사) - 38개
-- =============================================================================

alter table public.qz_ai_calls add constraint qz_ai_calls_pkey PRIMARY KEY (id);
alter table public.qz_ai_calls add constraint qz_ai_calls_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_ai_calls add constraint qz_ai_calls_user_id_fkey FOREIGN KEY (user_id) REFERENCES qz_profiles(user_id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_once UNIQUE (contest_id, player_id);
alter table public.qz_attempts add constraint qz_attempts_pkey PRIMARY KEY (id);
alter table public.qz_attempts add constraint qz_attempts_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_player_id_fkey FOREIGN KEY (player_id) REFERENCES qz_profiles(user_id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_late_chk CHECK (((late = false) OR (submitted_at IS NOT NULL)));
alter table public.qz_attempts add constraint qz_attempts_leave_count_chk CHECK ((leave_count >= 0));
alter table public.qz_attempts add constraint qz_attempts_question_order_chk CHECK (((array_length(question_order, 1) >= 5) AND (array_length(question_order, 1) <= 20)));
alter table public.qz_attempts add constraint qz_attempts_score_chk CHECK (((score IS NULL) OR (score >= 0)));
alter table public.qz_attempts add constraint qz_attempts_score_pairing_chk CHECK (((submitted_at IS NULL) = (score IS NULL)));
alter table public.qz_attempts add constraint qz_attempts_submit_order_chk CHECK (((submitted_at IS NULL) OR (submitted_at >= started_at)));
alter table public.qz_contest_sources add constraint qz_contest_sources_pkey PRIMARY KEY (contest_id);
alter table public.qz_contest_sources add constraint qz_contest_sources_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_contest_sources add constraint qz_contest_sources_len_chk CHECK ((char_length(source_text) <= 20000));
alter table public.qz_contests add constraint qz_contests_pkey PRIMARY KEY (id);
alter table public.qz_contests add constraint qz_contests_setter_id_fkey FOREIGN KEY (setter_id) REFERENCES qz_profiles(user_id) ON DELETE CASCADE;
alter table public.qz_contests add constraint qz_contests_len_max_chk CHECK ((ends_at <= (starts_at + '24:00:00'::interval)));
alter table public.qz_contests add constraint qz_contests_len_min_chk CHECK ((ends_at >= (starts_at + '00:06:00'::interval)));
alter table public.qz_contests add constraint qz_contests_title_chk CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 100)));
alter table public.qz_profiles add constraint qz_profiles_pkey PRIMARY KEY (user_id);
alter table public.qz_profiles add constraint qz_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.qz_profiles add constraint qz_profiles_display_name_chk CHECK (((char_length(btrim(display_name)) >= 1) AND (char_length(btrim(display_name)) <= 30)));
alter table public.qz_profiles add constraint qz_profiles_role_chk CHECK ((role = ANY (ARRAY['setter'::text, 'player'::text])));
alter table public.qz_questions add constraint qz_questions_pkey PRIMARY KEY (id);
alter table public.qz_questions add constraint qz_questions_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_questions add constraint qz_questions_body_chk CHECK (((char_length(btrim(body)) >= 1) AND (char_length(btrim(body)) <= 1000)));
alter table public.qz_questions add constraint qz_questions_choices_len_chk CHECK ((array_length(choices, 1) = 4));
alter table public.qz_questions add constraint qz_questions_choices_text_chk CHECK ((((char_length(btrim(choices[1])) >= 1) AND (char_length(btrim(choices[1])) <= 200)) AND ((char_length(btrim(choices[2])) >= 1) AND (char_length(btrim(choices[2])) <= 200)) AND ((char_length(btrim(choices[3])) >= 1) AND (char_length(btrim(choices[3])) <= 200)) AND ((char_length(btrim(choices[4])) >= 1) AND (char_length(btrim(choices[4])) <= 200))));
alter table public.qz_questions add constraint qz_questions_correct_chk CHECK (((correct_choice >= 1) AND (correct_choice <= 4)));
alter table public.qz_questions add constraint qz_questions_criterion_len_chk CHECK (((criterion IS NULL) OR (char_length(criterion) <= 300)));
alter table public.qz_questions add constraint qz_questions_evidence_len_chk CHECK (((evidence IS NULL) OR (char_length(evidence) <= 500)));
alter table public.qz_questions add constraint qz_questions_evidence_source_len_chk CHECK (((evidence_source IS NULL) OR (char_length(evidence_source) <= 300)));
alter table public.qz_responses add constraint qz_responses_pkey PRIMARY KEY (attempt_id, question_id);
alter table public.qz_responses add constraint qz_responses_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES qz_attempts(id) ON DELETE CASCADE;
alter table public.qz_responses add constraint qz_responses_question_id_fkey FOREIGN KEY (question_id) REFERENCES qz_questions(id) ON DELETE CASCADE;
alter table public.qz_responses add constraint qz_responses_choice_chk CHECK (((choice >= 1) AND (choice <= 4)));


-- =============================================================================
-- 3. 인덱스 - 9개
--   기본키와 고유 제약이 만든 인덱스 8개는 2절에 들어 있으므로 여기 다시 적지 않는다.
-- =============================================================================

CREATE INDEX qz_ai_calls_contest_idx ON public.qz_ai_calls USING btree (contest_id, called_at DESC);
CREATE INDEX qz_ai_calls_user_idx ON public.qz_ai_calls USING btree (user_id, called_at DESC);
CREATE INDEX qz_attempts_board_idx ON public.qz_attempts USING btree (contest_id, score DESC, submitted_at) WHERE ((submitted_at IS NOT NULL) AND (late = false));
CREATE INDEX qz_attempts_contest_idx ON public.qz_attempts USING btree (contest_id);
CREATE INDEX qz_attempts_player_idx ON public.qz_attempts USING btree (player_id);
CREATE INDEX qz_contests_setter_idx ON public.qz_contests USING btree (setter_id);
CREATE INDEX qz_contests_starts_at_idx ON public.qz_contests USING btree (starts_at DESC);
CREATE INDEX qz_questions_approved_idx ON public.qz_questions USING btree (contest_id) WHERE approved;
CREATE INDEX qz_questions_contest_idx ON public.qz_questions USING btree (contest_id);


-- =============================================================================
-- 4. RLS 켜기 - 7개 (테이블 전부)
-- =============================================================================

alter table public.qz_ai_calls enable row level security;
alter table public.qz_attempts enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_contests enable row level security;
alter table public.qz_profiles enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_responses enable row level security;


-- =============================================================================
-- 5. 정책 - 6개
--   모두 select 다. insert, update, delete 정책은 하나도 없다(쓰기는 8절 함수로만).
--   qz_ai_calls 에는 정책이 없다. RLS가 켜져 있어 아무 행도 읽히지 않는다.
-- =============================================================================

create policy qz_attempts_select_own
  on public.qz_attempts
  for select
  to authenticated
  using ((player_id = auth.uid()));

create policy qz_contest_sources_select_setter
  on public.qz_contest_sources
  for select
  to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_contest_sources.contest_id) AND (c.setter_id = auth.uid())))));

create policy qz_contests_select_all
  on public.qz_contests
  for select
  to anon, authenticated
  using (true);

create policy qz_profiles_select_own
  on public.qz_profiles
  for select
  to authenticated
  using ((user_id = auth.uid()));

create policy qz_questions_select_setter
  on public.qz_questions
  for select
  to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_contests c
  WHERE ((c.id = qz_questions.contest_id) AND (c.setter_id = auth.uid())))));

create policy qz_responses_select_own
  on public.qz_responses
  for select
  to authenticated
  using ((EXISTS ( SELECT 1
   FROM qz_attempts a
  WHERE ((a.id = qz_responses.attempt_id) AND (a.player_id = auth.uid())))));


-- =============================================================================
-- 6. 테이블 권한
--   Supabase는 public 스키마의 새 테이블에 anon, authenticated 권한을 기본으로 준다.
--   먼저 모두 거두고 select 만 다시 준다. RLS와 권한, 두 겹으로 막는다.
-- =============================================================================

revoke all on public.qz_profiles        from anon, authenticated;
revoke all on public.qz_contests        from anon, authenticated;
revoke all on public.qz_contest_sources from anon, authenticated;
revoke all on public.qz_questions       from anon, authenticated;
revoke all on public.qz_attempts        from anon, authenticated;
revoke all on public.qz_responses       from anon, authenticated;
revoke all on public.qz_ai_calls        from anon, authenticated;

-- 내보낸 지금 상태에 남아 있는 권한은 아래 7개가 전부다(insert, update, delete 없음).
grant select on public.qz_attempts to authenticated;
grant select on public.qz_contest_sources to authenticated;
grant select on public.qz_contests to anon;
grant select on public.qz_contests to authenticated;
grant select on public.qz_profiles to authenticated;
grant select on public.qz_questions to authenticated;
grant select on public.qz_responses to authenticated;


-- =============================================================================
-- 7. 시퀀스 권한
--   qz_ 시퀀스는 qz_ai_calls_id_seq 하나다(1절 identity 열이 만든다).
--   거둔 뒤에도 AI 초안은 동작한다. qz_ai_calls 에 insert 하는 qz_ai_quota 가
--   security definer 라 소유자 권한으로 돌기 때문이다.
--   report/evidence/EVIDENCE.md 사례 3.
-- =============================================================================

revoke all on sequence public.qz_ai_calls_id_seq from anon, authenticated;


-- =============================================================================
-- 8. 함수 - 24개 (이름 순)
--   모든 쓰기는 이 함수들로만 한다. 24개 가운데 21개가 security definer 이고,
--   그 21개에는 SET search_path TO 'public' 이 함께 붙어 있다(권한 상승 방지).
--   나머지 3개(qz_blocked, qz_norm, qz_ok)는 응답 모양을 만들거나 글을 다듬는
--   보조 함수여서 security definer 가 아니고, 9절에서 anon·authenticated 에
--   실행 권한을 주지 않는다.
--   주석을 더 길게 붙인 원본은 db/functions.sql 에 있다.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.qz_ai_quota(p_contest_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_approve_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_assert_before_start(p_contest_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_blocked(p_why text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  -- 공고 2.4절: 금지한 동작은 result에 「막힘」을 보여 준다.
  select jsonb_build_object('ok', false, 'result', '막힘: ' || p_why);
$function$
;

CREATE OR REPLACE FUNCTION public.qz_contest_attempts(p_contest_id uuid)
 RETURNS TABLE(player_name text, player_score integer, is_late boolean, submitted timestamp with time zone, leaves integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.display_name, a.score, a.late, a.submitted_at, a.leave_count
  from qz_attempts a
  join qz_profiles p on p.user_id = a.player_id
  where a.contest_id = p_contest_id
    and exists (
      select 1 from qz_contests c
      where c.id = p_contest_id and c.setter_id = auth.uid()
    )
  order by p.display_name;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_contest_summary(p_contest_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_create_contest(p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_delete_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_get_attempt(p_contest_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_leaderboard(p_contest_id uuid)
 RETURNS TABLE(rank_no integer, player_name text, player_score integer, elapsed_sec integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_my_answers(p_contest_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_my_role()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select role from qz_profiles where user_id = auth.uid();
$function$
;

CREATE OR REPLACE FUNCTION public.qz_norm(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g'));
$function$
;

CREATE OR REPLACE FUNCTION public.qz_ok(p_message text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_build_object('ok', true, 'result', p_message);
$function$
;

CREATE OR REPLACE FUNCTION public.qz_record_leave(p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_register(p_display_name text, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_reveal_at(p_contest_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select ends_at + interval '5 minutes'
  from qz_contests
  where id = p_contest_id;
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_answer(p_attempt_id uuid, p_question_id uuid, p_display integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_question(p_contest_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text DEFAULT NULL::text, p_evidence text DEFAULT NULL::text, p_evidence_source text DEFAULT NULL::text, p_source_text text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_save_source(p_contest_id uuid, p_source_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_start_attempt(p_contest_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_submit_answers(p_attempt_id uuid, p_answers jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_unapprove_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.qz_update_question(p_question_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text DEFAULT NULL::text, p_evidence text DEFAULT NULL::text, p_evidence_source text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
;


-- =============================================================================
-- 9. 함수 실행 권한
--   public(모든 역할)에서 먼저 거두고 필요한 역할에만 준다.
--   내보낸 지금 상태에서 anon·authenticated 가 실행할 수 있는 함수는 18개다.
--   나머지 6개(qz_assert_before_start, qz_blocked, qz_my_role, qz_norm, qz_ok,
--   qz_reveal_at)는 다른 함수 안에서만 불리므로 아무 역할에도 주지 않는다.
--   anon 이 부를 수 있는 것은 qz_leaderboard, qz_contest_summary 둘뿐이다(R44, R59).
-- =============================================================================

revoke all on function public.qz_ai_quota(p_contest_id uuid) from public;
revoke all on function public.qz_approve_question(p_question_id uuid) from public;
revoke all on function public.qz_assert_before_start(p_contest_id uuid) from public;
revoke all on function public.qz_blocked(p_why text) from public;
revoke all on function public.qz_contest_attempts(p_contest_id uuid) from public;
revoke all on function public.qz_contest_summary(p_contest_id uuid) from public;
revoke all on function public.qz_create_contest(p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) from public;
revoke all on function public.qz_delete_question(p_question_id uuid) from public;
revoke all on function public.qz_get_attempt(p_contest_id uuid) from public;
revoke all on function public.qz_leaderboard(p_contest_id uuid) from public;
revoke all on function public.qz_my_answers(p_contest_id uuid) from public;
revoke all on function public.qz_my_role() from public;
revoke all on function public.qz_norm(p_text text) from public;
revoke all on function public.qz_ok(p_message text) from public;
revoke all on function public.qz_record_leave(p_attempt_id uuid) from public;
revoke all on function public.qz_register(p_display_name text, p_role text) from public;
revoke all on function public.qz_reveal_at(p_contest_id uuid) from public;
revoke all on function public.qz_save_answer(p_attempt_id uuid, p_question_id uuid, p_display integer) from public;
revoke all on function public.qz_save_question(p_contest_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text, p_evidence text, p_evidence_source text, p_source_text text) from public;
revoke all on function public.qz_save_source(p_contest_id uuid, p_source_text text) from public;
revoke all on function public.qz_start_attempt(p_contest_id uuid) from public;
revoke all on function public.qz_submit_answers(p_attempt_id uuid, p_answers jsonb) from public;
revoke all on function public.qz_unapprove_question(p_question_id uuid) from public;
revoke all on function public.qz_update_question(p_question_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text, p_evidence text, p_evidence_source text) from public;

grant execute on function public.qz_ai_quota(p_contest_id uuid) to authenticated;
grant execute on function public.qz_approve_question(p_question_id uuid) to authenticated;
grant execute on function public.qz_contest_attempts(p_contest_id uuid) to authenticated;
grant execute on function public.qz_contest_summary(p_contest_id uuid) to anon, authenticated;
grant execute on function public.qz_create_contest(p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone) to authenticated;
grant execute on function public.qz_delete_question(p_question_id uuid) to authenticated;
grant execute on function public.qz_get_attempt(p_contest_id uuid) to authenticated;
grant execute on function public.qz_leaderboard(p_contest_id uuid) to anon, authenticated;
grant execute on function public.qz_my_answers(p_contest_id uuid) to authenticated;
grant execute on function public.qz_record_leave(p_attempt_id uuid) to authenticated;
grant execute on function public.qz_register(p_display_name text, p_role text) to authenticated;
grant execute on function public.qz_save_answer(p_attempt_id uuid, p_question_id uuid, p_display integer) to authenticated;
grant execute on function public.qz_save_question(p_contest_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text, p_evidence text, p_evidence_source text, p_source_text text) to authenticated;
grant execute on function public.qz_save_source(p_contest_id uuid, p_source_text text) to authenticated;
grant execute on function public.qz_start_attempt(p_contest_id uuid) to authenticated;
grant execute on function public.qz_submit_answers(p_attempt_id uuid, p_answers jsonb) to authenticated;
grant execute on function public.qz_unapprove_question(p_question_id uuid) to authenticated;
grant execute on function public.qz_update_question(p_question_id uuid, p_body text, p_choices text[], p_correct_choice integer, p_criterion text, p_evidence text, p_evidence_source text) to authenticated;


-- =============================================================================
-- 10. 적용 뒤 점검 (이 절만 손으로 적은 것이고 내보낸 것이 아니다)
--   읽기만 한다. 결과를 보고서 증거로 쓸 수 있다.
--   이전 판에서는 5절이었다. 내보낸 판에서 절 번호가 10절로 바뀌었다.
-- =============================================================================

-- 10.1 테이블 이름이 모두 qz_로 시작하는가 (R75)
--   기대: 7행
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
order by table_name;

-- 10.2 RLS가 모두 켜졌는가 (S2)
--   기대: 7행 모두 relrowsecurity = true
--   relkind = 'r'(보통 테이블)로 좁혀야 한다. pg_class에는 테이블만 있지 않고
--   색인(relkind='i')과 시퀀스(relkind='S')도 들어 있다. 제약이 만든 색인까지
--   이름이 qz_로 시작하므로 이 조건을 빼면 25행이 나오고, 그것들의 relrowsecurity는
--   언제나 false다. 그러면 S2를 확인하려고 만든 쿼리가 거꾸로 「RLS가 꺼진 것이
--   18개 있다」고 잘못 읽히게 된다. report/evidence/EVIDENCE.md 사례 1.
select relname as table_name, relrowsecurity as rls_on
from pg_class
where relnamespace = 'public'::regnamespace
  and relkind = 'r'
  and relname like 'qz!_%' escape '!'
order by relname;

-- 10.3 anon·authenticated에 쓰기 권한이 남아 있는가 (R47)
--   기대: 0행
select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
  and grantee in ('anon', 'authenticated')
  and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
order by table_name, grantee, privilege_type;

-- 10.4 어떤 select 권한이 남았는가
--   기대: 7행. qz_contests는 anon·authenticated, 나머지 5개는 authenticated만,
--         qz_ai_calls는 없음
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
  and grantee in ('anon', 'authenticated')
order by table_name, grantee;

-- 10.5 정책 목록 (R34, R38, S3)
--   기대: 6개. qz_ai_calls에는 정책이 없다. cmd는 모두 SELECT다.
select tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public'
  and tablename like 'qz!_%' escape '!'
order by tablename, policyname;

-- 10.6 공고 2.7.3항의 필수 열이 모두 있는가 (R76)
--   기대: 아래 23행이 모두 나온다
select table_name, column_name
from information_schema.columns
where table_schema = 'public'
  and (table_name::text, column_name::text) in (
    ('qz_profiles','user_id'), ('qz_profiles','display_name'), ('qz_profiles','role'),
    ('qz_contests','id'), ('qz_contests','setter_id'), ('qz_contests','title'),
    ('qz_contests','starts_at'), ('qz_contests','ends_at'),
    ('qz_questions','id'), ('qz_questions','contest_id'), ('qz_questions','body'),
    ('qz_questions','choices'), ('qz_questions','correct_choice'), ('qz_questions','approved'),
    ('qz_attempts','id'), ('qz_attempts','contest_id'), ('qz_attempts','player_id'),
    ('qz_attempts','started_at'), ('qz_attempts','submitted_at'), ('qz_attempts','score'),
    ('qz_responses','attempt_id'), ('qz_responses','question_id'), ('qz_responses','choice')
  )
order by table_name, column_name;

-- 10.7 시퀀스에 anon·authenticated 권한이 남아 있는가 (7절)
--   기대: 0행. 행이 나오면 7절의 revoke를 다시 실행한다.
--   role_usage_grants는 usage만 보여 주는 뷰다. select·update까지 보려면
--   has_sequence_privilege나 pg_class.relacl을 봐야 한다.
--   역할을 postgres·service_role로 바꾸어 돌리면 행이 나와야 한다(쿼리 자체 확인).
select c.relname as sequence_name, r.rolname as grantee,
       has_sequence_privilege(r.rolname, c.oid, 'SELECT') as select_on,
       has_sequence_privilege(r.rolname, c.oid, 'UPDATE') as update_on,
       has_sequence_privilege(r.rolname, c.oid, 'USAGE')  as usage_on
from pg_class c
cross join (select unnest(array['anon', 'authenticated']) as rolname) r
where c.relnamespace = 'public'::regnamespace
  and c.relkind = 'S'
  and c.relname like 'qz!_%' escape '!'
  and (has_sequence_privilege(r.rolname, c.oid, 'SELECT')
    or has_sequence_privilege(r.rolname, c.oid, 'UPDATE')
    or has_sequence_privilege(r.rolname, c.oid, 'USAGE'))
order by c.relname, r.rolname;

-- 10.8 함수에 security definer와 search_path가 있는가, 누가 실행할 수 있는가
--   기대: 24행. prosecdef가 true인 21개에는 proconfig에 search_path=public이 있고,
--         false인 3개(qz_blocked, qz_norm, qz_ok)는 acl에 anon·authenticated가 없다.
select p.proname,
       p.prosecdef as security_definer,
       array_to_string(p.proconfig, ', ') as settings,
       has_function_privilege('anon', p.oid, 'EXECUTE')          as anon_실행,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_실행
from pg_proc p
join pg_namespace ns on ns.oid = p.pronamespace
where ns.nspname = 'public'
  and p.proname like 'qz!_%' escape '!'
order by p.proname;
