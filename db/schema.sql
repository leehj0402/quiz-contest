-- =============================================================================
-- 공정한 온라인 퀴즈 대회 웹 앱 - DB 정의 (테이블, 제약, 정책)
--
-- 공고 2.7.2항이 요구하는 파일이다. 근거 문서:
--   docs/기말 과제 공고 261126.md (커밋 890dd1e)
--   docs/DESIGN.md 2절(데이터 구조), 3절(접근 제한)
--   docs/PRD.md (규칙 R1~R81, 보안 수칙 S1~S6)
--
-- 설계의 뼈대
--   1) 모든 qz_ 테이블에 RLS를 켠다.
--   2) anon·authenticated의 insert/update/delete 권한을 거둔다.
--      → 쓰기는 security definer 함수로만 한다(db/functions.sql, 다음 단계).
--   3) select는 꼭 필요한 것만 정책으로 허용한다.
--   4) publishable 키는 공개된 값이다(공고 4.1절 3번). 앱 화면을 거치지 않은
--      직접 요청도 규칙을 어길 수 없어야 한다(보안 수칙 S2).
--
-- 실행: Supabase 대시보드 → SQL Editor에 붙여넣고 Run.
--       같은 파일을 여러 번 실행해도 되게 만들었다(idempotent).
-- 주의: gen_random_uuid()는 PostgreSQL 13 이상에 기본으로 있다. Supabase는 15 이상이므로
--       확장을 따로 만들지 않는다.
-- =============================================================================


-- =============================================================================
-- 1. 테이블과 제약
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1.1 qz_profiles : 사용자와 역할
--   공고 2.7.3항 필수 열: user_id, display_name, role
--   role 열은 다른 테이블로 옮기지 않는다(R77, 공고 4.2절 1번 채점용 계정).
-- -----------------------------------------------------------------------------
create table if not exists qz_profiles (
  user_id      uuid        primary key references auth.users(id) on delete cascade,
  display_name text        not null,
  role         text        not null,
  created_at   timestamptz not null default now(),

  -- R5: 역할은 setter 또는 player
  constraint qz_profiles_role_chk
    check (role in ('setter', 'player')),
  -- S4: 입력 길이 제한(표시 이름 30자)
  constraint qz_profiles_display_name_chk
    check (char_length(btrim(display_name)) between 1 and 30)
);

comment on table  qz_profiles              is '사용자와 역할. 역할은 한 번 정하면 바꿀 수 없다(R4).';
comment on column qz_profiles.role         is 'setter 또는 player. 이 테이블에서 옮기지 않는다(R77).';
comment on column qz_profiles.display_name is '순위표에 보이는 이름. 이메일은 쓰지 않는다(R42, S3).';


-- -----------------------------------------------------------------------------
-- 1.2 qz_contests : 대회
--   공고 2.7.3항 필수 열: id, setter_id, title, starts_at, ends_at
--   이 테이블만 누구나 읽는다(3.2절 정책). 비밀이 없는 값만 둔다.
-- -----------------------------------------------------------------------------
create table if not exists qz_contests (
  id         uuid        primary key default gen_random_uuid(),
  setter_id  uuid        not null references qz_profiles(user_id) on delete cascade,
  title      text        not null,
  starts_at  timestamptz not null,
  ends_at    timestamptz not null,
  created_at timestamptz not null default now(),

  -- S4: 대회 이름 100자
  constraint qz_contests_title_chk
    check (char_length(btrim(title)) between 1 and 100),
  -- R13: 대회 길이는 6분 이상 24시간 이하
  --   함수에서도 검사하지만, 제약은 함수에 버그가 있어도 깨지지 않는 마지막 방어선이다.
  constraint qz_contests_len_min_chk
    check (ends_at >= starts_at + interval '6 minutes'),
  constraint qz_contests_len_max_chk
    check (ends_at <= starts_at + interval '24 hours')
);

create index if not exists qz_contests_setter_idx    on qz_contests (setter_id);
create index if not exists qz_contests_starts_at_idx on qz_contests (starts_at desc);

comment on table  qz_contests           is '대회. 누구나 읽을 수 있다(R3, R44, R59).';
comment on column qz_contests.starts_at is '이 시각이 지나면 출제자도 문항·정답·시각을 고칠 수 없다(R16).';
comment on column qz_contests.ends_at   is '정답 공개 시각은 ends_at + 5분이다(R34).';


-- -----------------------------------------------------------------------------
-- 1.3 qz_contest_sources : 대회의 자료 (더한 테이블)
--   까닭: 자료에 근거 문장(R52)이 그대로 있어 답이 드러난다. qz_contests에 열로 두면
--         "대회는 누구나 읽기" 정책에 자료가 함께 딸려 나간다. 그래서 테이블을 가른다.
--   대회당 1행이므로 contest_id를 그대로 PK로 둔다(저장은 upsert 한 번).
-- -----------------------------------------------------------------------------
create table if not exists qz_contest_sources (
  contest_id  uuid        primary key references qz_contests(id) on delete cascade,
  source_text text        not null,
  updated_at  timestamptz not null default now(),

  -- S4: 자료 20000자. AI 호출 비용의 상한도 함께 정한다(S5).
  constraint qz_contest_sources_len_chk
    check (char_length(source_text) <= 20000)
);

comment on table qz_contest_sources is '대회의 자료(붙여 넣은 글). 그 대회 출제자만 읽는다. 자료에 답이 드러나기 때문이다.';


-- -----------------------------------------------------------------------------
-- 1.4 qz_questions : 문항
--   공고 2.7.3항 필수 열: id, contest_id, body, choices, correct_choice, approved
--   더한 열: criterion, evidence, evidence_source, created_at
--   정답(correct_choice)이 이 테이블에 있으므로 그 대회 출제자만 select한다.
-- -----------------------------------------------------------------------------
create table if not exists qz_questions (
  id              uuid        primary key default gen_random_uuid(),
  contest_id      uuid        not null references qz_contests(id) on delete cascade,
  body            text        not null,
  choices         text[]      not null,
  correct_choice  int         not null,
  approved        boolean     not null default false,
  criterion       text,
  evidence        text,
  evidence_source text,
  created_at      timestamptz not null default now(),

  -- S4: 본문 1000자 (docs/DESIGN.md 5.10절)
  constraint qz_questions_body_chk
    check (char_length(btrim(body)) between 1 and 1000),
  -- 선택지는 정확히 4개(4지선다, R7)
  constraint qz_questions_choices_len_chk
    check (array_length(choices, 1) = 4),
  -- S4: 선택지 200자. CHECK 안에는 부질의를 쓸 수 없어 네 칸을 그대로 적는다.
  constraint qz_questions_choices_text_chk
    check (
      char_length(btrim(choices[1])) between 1 and 200 and
      char_length(btrim(choices[2])) between 1 and 200 and
      char_length(btrim(choices[3])) between 1 and 200 and
      char_length(btrim(choices[4])) between 1 and 200
    ),
  -- 정답은 섞기 전 번호 1~4 (공고 2.7.3항)
  constraint qz_questions_correct_chk
    check (correct_choice between 1 and 4),
  -- S4: 판단 기준 300자, 근거 문장 500자, 근거의 출처 300자
  constraint qz_questions_criterion_len_chk
    check (criterion is null or char_length(criterion) <= 300),
  constraint qz_questions_evidence_len_chk
    check (evidence is null or char_length(evidence) <= 500),
  constraint qz_questions_evidence_source_len_chk
    check (evidence_source is null or char_length(evidence_source) <= 300)
);

create index if not exists qz_questions_contest_idx  on qz_questions (contest_id);
create index if not exists qz_questions_approved_idx on qz_questions (contest_id) where approved;

comment on table  qz_questions                 is '문항. 정답이 들어 있으므로 그 대회 출제자만 읽는다(R34).';
comment on column qz_questions.choices         is '선택지 4개. 섞기 전 출제자가 넣은 순서.';
comment on column qz_questions.correct_choice  is '정답 번호 1~4. 섞기 전 순서의 번호(공고 2.7.3항).';
comment on column qz_questions.approved        is '기본값 false. 손으로 넣든 AI가 만들든 초안으로 시작한다(R10).';
comment on column qz_questions.criterion       is '판단 기준. 최상급 표현이 있으면 필수(R51).';
comment on column qz_questions.evidence        is '근거 문장. 자료에 그대로 있어야 승인된다(R52).';
comment on column qz_questions.evidence_source is '근거의 출처. 비어 있으면 승인할 수 없다(R53).';


-- -----------------------------------------------------------------------------
-- 1.5 qz_attempts : 응시
--   공고 2.7.3항 필수 열: id, contest_id, player_id, started_at, submitted_at, score
--   더한 열: late, leave_count, question_order, choice_order
-- -----------------------------------------------------------------------------
create table if not exists qz_attempts (
  id             uuid        primary key default gen_random_uuid(),
  contest_id     uuid        not null references qz_contests(id) on delete cascade,
  player_id      uuid        not null references qz_profiles(user_id) on delete cascade,
  started_at     timestamptz not null default now(),
  submitted_at   timestamptz,
  score          int,
  late           boolean     not null default false,
  leave_count    int         not null default 0,
  question_order uuid[]      not null,
  choice_order   jsonb       not null,

  -- R17, R18: 한 대회에 한 번만 응시한다.
  --   함수에서도 검사하지만, 동시에 두 요청이 오면 검사와 삽입 사이에 틈이 생긴다.
  --   유일 제약은 그 틈에서도 두 번째 삽입을 반드시 실패시킨다.
  constraint qz_attempts_once
    unique (contest_id, player_id),

  constraint qz_attempts_leave_count_chk
    check (leave_count >= 0),
  constraint qz_attempts_score_chk
    check (score is null or score >= 0),
  -- 제출 시각은 시작 시각보다 앞설 수 없다
  constraint qz_attempts_submit_order_chk
    check (submitted_at is null or submitted_at >= started_at),
  -- 미제출이면 점수가 없고, 제출했으면 점수가 있다
  constraint qz_attempts_score_pairing_chk
    check ((submitted_at is null) = (score is null)),
  -- R15: 응시는 승인 문항 5~20개일 때만 시작되므로 섞은 순서의 길이도 그 범위다
  constraint qz_attempts_question_order_chk
    check (array_length(question_order, 1) between 5 and 20),
  -- late는 제출한 응시에만 쓸 수 있다
  constraint qz_attempts_late_chk
    check (late = false or submitted_at is not null)
);

create index if not exists qz_attempts_contest_idx on qz_attempts (contest_id);
create index if not exists qz_attempts_player_idx  on qz_attempts (player_id);
-- 순위표용: 제한 시간 안에 제출한 응시만 본다(R40)
create index if not exists qz_attempts_board_idx
  on qz_attempts (contest_id, score desc, submitted_at)
  where submitted_at is not null and late = false;

comment on table  qz_attempts                is '응시. 한 대회에 한 번만(R17).';
comment on column qz_attempts.late           is '제한 시간(5분)을 넘겨 제출했는가. 지각은 0점이고 순위표에서 빠진다(R22, R40).';
comment on column qz_attempts.leave_count    is '응시 화면을 벗어난 횟수. 점수에 영향을 주지 않는다(R30, R31).';
comment on column qz_attempts.question_order is '섞은 문항 순서. 시작 때 한 번 정해 저장한다. 이어 풀기(R20)와 번호 환원에 쓴다.';
comment on column qz_attempts.choice_order   is '문항별 선택지 순서. {"<question_id>": [3,1,4,2]} - 보이는 자리마다 섞기 전 번호.';


-- -----------------------------------------------------------------------------
-- 1.6 qz_responses : 답안
--   공고 2.7.3항 필수 열: attempt_id, question_id, choice
-- -----------------------------------------------------------------------------
create table if not exists qz_responses (
  attempt_id  uuid not null references qz_attempts(id)  on delete cascade,
  question_id uuid not null references qz_questions(id) on delete cascade,
  choice      int  not null,

  -- 한 문항에 답은 하나
  primary key (attempt_id, question_id),
  -- 섞기 전 번호 1~4 (공고 2.7.3항)
  constraint qz_responses_choice_chk
    check (choice between 1 and 4)
);

comment on table  qz_responses        is '답안. 제출한 뒤에는 바꿀 수 없다(R19). update·delete 권한을 주지 않는다.';
comment on column qz_responses.choice is '고른 선택지 번호 1~4. 섞기 전 순서의 번호(공고 2.7.3항).';


-- -----------------------------------------------------------------------------
-- 1.7 qz_ai_calls : AI 초안 호출 기록 (더한 테이블)
--   까닭: 호출 횟수 제한(S5)을 메모리에 세면 Vercel의 여러 서버 인스턴스에서 우회된다.
--         DB에 기록해야 정확하다. 화면에 쓸 일이 없으므로 select 정책을 두지 않는다.
-- -----------------------------------------------------------------------------
create table if not exists qz_ai_calls (
  id         bigint      primary key generated always as identity,
  contest_id uuid        not null references qz_contests(id) on delete cascade,
  user_id    uuid        not null references qz_profiles(user_id) on delete cascade,
  called_at  timestamptz not null default now()
);

create index if not exists qz_ai_calls_contest_idx on qz_ai_calls (contest_id, called_at desc);
create index if not exists qz_ai_calls_user_idx    on qz_ai_calls (user_id, called_at desc);

comment on table qz_ai_calls is 'AI 초안 호출 기록. 횟수 제한(S5)에만 쓴다. 아무도 select하지 못한다.';


-- =============================================================================
-- 2. RLS 켜기
--   하나라도 빠지면 publishable 키로 그 테이블 전체가 읽힌다(S2).
--   테이블을 더할 때마다 이 목록에 넣는다.
-- =============================================================================

alter table qz_profiles        enable row level security;
alter table qz_contests        enable row level security;
alter table qz_contest_sources enable row level security;
alter table qz_questions       enable row level security;
alter table qz_attempts        enable row level security;
alter table qz_responses       enable row level security;
alter table qz_ai_calls        enable row level security;


-- =============================================================================
-- 3. 테이블 권한
--   Supabase는 public 스키마의 새 테이블에 anon·authenticated 권한을 기본으로 준다.
--   그래서 먼저 모두 거두고, select만 필요한 곳에 다시 준다.
--
--   RLS만 켜고 권한을 그대로 두면 정책을 하나 잘못 써도 바로 쓰기가 열린다.
--   권한 자체를 거두면 정책 실수가 쓰기로 이어지지 않는다. 두 겹으로 막는다(R47).
-- =============================================================================

revoke all on qz_profiles        from anon, authenticated;
revoke all on qz_contests        from anon, authenticated;
revoke all on qz_contest_sources from anon, authenticated;
revoke all on qz_questions       from anon, authenticated;
revoke all on qz_attempts        from anon, authenticated;
revoke all on qz_responses       from anon, authenticated;
revoke all on qz_ai_calls        from anon, authenticated;

-- 외부인도 대회 목록과 대회 화면을 봐야 한다(R3, R59)
grant select on qz_contests to anon, authenticated;

-- 로그인한 사용자만. 어느 행이 보이는지는 4절 정책이 정한다.
grant select on qz_profiles        to authenticated;
grant select on qz_contest_sources to authenticated;
grant select on qz_questions       to authenticated;
grant select on qz_attempts        to authenticated;
grant select on qz_responses       to authenticated;

-- qz_ai_calls: 아무에게도 주지 않는다.

-- insert/update/delete는 어느 역할에도 주지 않는다.
-- 쓰기는 security definer 함수로만 한다(db/functions.sql).
-- 순위표(R44)는 anon이 테이블을 읽지 않고 qz_leaderboard 함수로 받는다.

-- 3.1 시퀀스 권한
--   테이블만 거두면 시퀀스가 남는다. Supabase는 public 스키마의 새 시퀀스에도
--   anon·authenticated 권한(select·update·usage)을 기본으로 준다. qz_ 가운데
--   시퀀스를 쓰는 것은 qz_ai_calls.id(bigserial)뿐이다.
--
--   qz_ai_calls에 insert 하는 것은 security definer 함수 qz_ai_quota이고, 그 함수는
--   소유자(postgres) 권한으로 돌므로 거두어도 AI 초안 경로는 그대로 동작한다.
--   report/evidence/EVIDENCE.md 사례 3에 거둔 뒤 실제로 눌러 본 결과를 적었다.
revoke all on sequence qz_ai_calls_id_seq from anon, authenticated;


-- =============================================================================
-- 4. select 정책
--   docs/DESIGN.md 3.2절 표와 같아야 한다.
--   insert/update/delete 정책은 하나도 만들지 않는다. 쓰기를 막는 두 번째 겹이다.
-- =============================================================================

-- 4.1 qz_profiles : 본인 행만
--   까닭: 남의 이메일·역할을 모아 볼 수 없게 한다(S3). 순위표에 필요한 display_name은
--         qz_leaderboard 함수가 선별해 준다.
drop policy if exists qz_profiles_select_own on qz_profiles;
create policy qz_profiles_select_own
  on qz_profiles for select to authenticated
  using (user_id = auth.uid());

-- 4.2 qz_contests : 누구나
--   까닭: 외부인이 대회 목록 → 대회 화면 → 순위표로 갈 수 있어야 한다(R3, R59).
--         이 테이블에는 이름·시각·출제자 번호뿐이고 비밀이 없다.
drop policy if exists qz_contests_select_all on qz_contests;
create policy qz_contests_select_all
  on qz_contests for select to anon, authenticated
  using (true);

-- 4.3 qz_questions : 그 대회 출제자만
--   까닭: 행에 correct_choice가 있다. 정답 공개 시각 전에는 그 대회 출제자 말고
--         누구도 정답을 볼 수 없다(R34). 응시자에게는 이 테이블을 열지 않고
--         qz_get_attempt 함수가 정답 열을 떼고 준다.
--   정답 공개 뒤에도 이 정책을 열지 않는다. 시각 판단을 정책에 넣으면 검증이 어려워지므로
--   시각 판단은 함수 한 곳에만 둔다.
drop policy if exists qz_questions_select_setter on qz_questions;
create policy qz_questions_select_setter
  on qz_questions for select to authenticated
  using (
    exists (
      select 1 from qz_contests c
      where c.id = qz_questions.contest_id
        and c.setter_id = auth.uid()
    )
  );

-- 4.4 qz_contest_sources : 그 대회 출제자만
--   까닭: 자료에 근거 문장이 그대로 있어 답이 드러난다.
drop policy if exists qz_contest_sources_select_setter on qz_contest_sources;
create policy qz_contest_sources_select_setter
  on qz_contest_sources for select to authenticated
  using (
    exists (
      select 1 from qz_contests c
      where c.id = qz_contest_sources.contest_id
        and c.setter_id = auth.uid()
    )
  );

-- 4.5 qz_attempts : 본인 것만
--   까닭: 남의 응시(점수·시각)를 볼 수 없어야 한다(R38, R39).
--         출제자의 응시 목록은 qz_contest_attempts 함수가 소유자에게만 준다.
drop policy if exists qz_attempts_select_own on qz_attempts;
create policy qz_attempts_select_own
  on qz_attempts for select to authenticated
  using (player_id = auth.uid());

-- 4.6 qz_responses : 본인 것만
--   까닭: 남의 답안은 정답 공개 시각이 지난 뒤에도 볼 수 없다(R38).
drop policy if exists qz_responses_select_own on qz_responses;
create policy qz_responses_select_own
  on qz_responses for select to authenticated
  using (
    exists (
      select 1 from qz_attempts a
      where a.id = qz_responses.attempt_id
        and a.player_id = auth.uid()
    )
  );

-- 4.7 qz_ai_calls : 정책 없음
--   RLS가 켜져 있고 정책이 없으므로 anon·authenticated는 한 행도 보지 못한다.
--   security definer 함수만 쓴다.


-- =============================================================================
-- 5. 적용 뒤 점검 (이 절은 읽기만 한다. 결과를 보고서 증거로 쓸 수 있다)
-- =============================================================================

-- 5.1 테이블 이름이 모두 qz_로 시작하는가 (R75)
--   기대: 7행
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
order by table_name;

-- 5.2 RLS가 모두 켜졌는가 (S2)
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

-- 5.3 anon·authenticated에 쓰기 권한이 남아 있는가 (R47)
--   기대: 0행
select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
  and grantee in ('anon', 'authenticated')
  and privilege_type in ('INSERT', 'UPDATE', 'DELETE', 'TRUNCATE')
order by table_name, grantee, privilege_type;

-- 5.4 어떤 select 권한이 남았는가
--   기대: qz_contests는 anon·authenticated, 나머지 5개는 authenticated만,
--         qz_ai_calls는 없음
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name like 'qz!_%' escape '!'
  and grantee in ('anon', 'authenticated')
order by table_name, grantee;

-- 5.5 정책 목록 (R34, R38, S3)
--   기대: 6개. qz_ai_calls에는 정책이 없다. cmd는 모두 SELECT다.
select tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public'
  and tablename like 'qz!_%' escape '!'
order by tablename, policyname;

-- 5.6 공고 2.7.3항의 필수 열이 모두 있는가 (R76)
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

-- 5.7 시퀀스에 anon·authenticated 권한이 남아 있는가 (3.1절)
--   기대: 0행. 행이 나오면 3.1절의 revoke를 다시 실행한다.
--   role_usage_grants는 usage만 보여 주는 뷰다. select·update까지 보려면
--   has_sequence_privilege나 pg_class.relacl을 봐야 한다.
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

-- =============================================================================
-- 다음 단계: db/functions.sql
--   쓰기 함수(qz_register, qz_create_contest, qz_save_question, qz_approve_question,
--   qz_start_attempt, qz_submit_answers 등)와 읽기 함수(qz_get_attempt, qz_my_answers,
--   qz_leaderboard, qz_contest_attempts, qz_contest_summary)를 만들고,
--   함수 실행 권한을 public에서 거둔 뒤 필요한 역할에만 준다.
--   모든 함수에 security definer 와 set search_path = public 을 붙인다.
-- =============================================================================
