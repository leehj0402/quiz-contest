# 설계: 공정한 온라인 퀴즈 대회 웹 앱

- 근거 문서: `docs/기말 과제 공고 261126.md`(커밋 `890dd1e`), `docs/PRD.md`
- 규칙 번호 R1~R81과 보안 수칙 S1~S6은 `docs/PRD.md`를 가리킴
- 작성: 2026-12-09

## 1. 구성

| 항목 | 결정 |
|---|---|
| 프레임워크 | Next.js (App Router), **JavaScript** |
| DB·인증 | Supabase, `@supabase/ssr` |
| 배포 | Vercel |
| 접근 제한 | **2가지 방식을 함께 씀** (강의 7장 + 강의 8장) |
| AI | 오픈라우터 (서버 액션에서만 호출) |

### 1.1 왜 App Router + JavaScript인가

- 이유: 서버 컴포넌트와 서버 액션이 기본이므로 "비밀 값과 권한 검사를 서버에 둔다"는 설계(S1, R47)가 자연스럽게 강제됨. 브라우저로 내려갈 코드와 서버에만 남을 코드가 파일 단위로 갈림
- 이유: TypeScript를 쓰지 않는 까닭은 마감까지 5일(12/9~12/14)뿐이고, 형 오류를 잡는 시간보다 규칙 검증과 허점 점검에 시간을 쓰는 것이 배점(허점 점검 10점, 보고서 30점)에 유리하기 때문임

### 1.2 왜 접근 제한을 2가지 방식 함께 쓰는가

공고 2.7.1항은 강의 7장 방식(서버가 선별해 전송), 강의 8장 방식(Supabase 로그인과 RLS) 가운데 하나만 써도 된다고 함. 그럼에도 둘을 함께 쓰는 까닭은 다음과 같음.

- 이유: publishable 키는 공고 4.1절 3번에 따라 제출하므로 공개된 값임(S2). 7장 방식만 쓰면 앱 화면을 거치지 않은 직접 요청(`curl` + publishable 키)을 막을 수 없음
- 이유: 8장 방식(RLS)만 쓰면 "정답 공개 시각 전에는 정오를 보이지 않음"(R36) 같은 **응답 모양**에 관한 규칙을 정책만으로 다루기 어려움. 선별해 전송하는 층이 필요함
- 이유: 공고 3.1.1항의 허점 점검은 "요청을 보내거나 저장소를 점검해" 평가함. 즉 화면을 거친 요청과 거치지 않은 요청이 **둘 다** 시험됨. 두 층이 모두 있어야 양쪽을 막음
- 정리: **RLS와 테이블 권한이 바닥을 막고(8장), 서버 함수와 서버 컴포넌트가 응답 모양을 정한다(7장).**

### 1.3 요청 흐름

```
브라우저
  │  (publishable 키 / 로그인 세션 쿠키)
  │
  ├─ 읽기 ─────────► Supabase PostgREST ─► RLS 정책 ─► 테이블 select
  │                   (select만 허용)
  │
  ├─ 읽기(선별) ───► Postgres 함수(security definer) ─► 응답 모양 결정
  │                   qz_get_attempt / qz_my_answers / qz_leaderboard / qz_contest_attempts
  │
  └─ 쓰기 ─────────► Next.js 서버 액션 ─► Postgres 함수(security definer)
                       (입력 길이 검사)      auth.uid(), 역할, 소유자, now() 검사
```

- 쓰기는 **반드시** 서버 함수를 지나게 함. 브라우저가 테이블에 직접 insert/update/delete 할 경로를 남기지 않음
- 이유: 규칙 검사 지점이 한 곳으로 모임. 검사 지점이 화면·서버 액션·정책에 흩어지면 한 곳만 빠져도 허점이 됨(공고 1.2절 "규칙을 어떻게 어길 수 있는지 스스로 생각해 시험하고 막아야 함")

## 2. 데이터 구조

공고 2.7.3항의 테이블·열 이름은 그대로 쓰고(R76), 필요한 열과 테이블을 더함. `role` 열은 옮기지 않음(R77).

### 2.1 테이블

#### `qz_profiles`

| 열 | 형 | 설명 |
|---|---|---|
| `user_id` | `uuid` PK, `references auth.users(id)` | 공고 필수 |
| `display_name` | `text not null` | 공고 필수. 순위표에 보이는 이름 |
| `role` | `text not null check (role in ('setter','player'))` | 공고 필수. **다른 테이블로 옮기지 않음(R77)** |
| `created_at` | `timestamptz not null default now()` | 추가 |

#### `qz_contests`

| 열 | 형 | 설명 |
|---|---|---|
| `id` | `uuid` PK `default gen_random_uuid()` | 공고 필수 |
| `setter_id` | `uuid not null references qz_profiles(user_id)` | 공고 필수 |
| `title` | `text not null check (char_length(title) between 1 and 100)` | 공고 필수 |
| `starts_at` | `timestamptz not null` | 공고 필수 |
| `ends_at` | `timestamptz not null` | 공고 필수 |
| | `check (ends_at >= starts_at + interval '6 minutes')` | R13 |
| | `check (ends_at <= starts_at + interval '24 hours')` | R13 |

- 이유: 대회 길이(6분~24시간)를 DB 제약으로도 둠. 함수에서 검사하지만, 제약은 함수에 버그가 있어도 깨지지 않는 마지막 방어선임

#### `qz_contest_sources` (추가)

| 열 | 형 | 설명 |
|---|---|---|
| `contest_id` | `uuid` PK `references qz_contests(id) on delete cascade` | 대회당 1행 |
| `source_text` | `text not null check (char_length(source_text) <= 20000)` | 붙여 넣은 자료 |
| `updated_at` | `timestamptz not null default now()` | |

- 이유: **자료에 답이 들어 있음.** 근거 문장(R52)이 자료에서 그대로 따온 문장이므로, 자료를 읽으면 정답을 좁힐 수 있음. `qz_contests`에 열로 두면 "대회는 누구나 읽기" 정책에 자료가 함께 딸려 나가므로, 테이블을 갈라 읽기 권한을 따로 줌
- 이유: 대회당 1행이므로 `contest_id`를 그대로 PK로 둠. 저장은 upsert 한 번으로 끝남

#### `qz_questions`

| 열 | 형 | 설명 |
|---|---|---|
| `id` | `uuid` PK | 공고 필수 |
| `contest_id` | `uuid not null references qz_contests(id) on delete cascade` | 공고 필수 |
| `body` | `text not null check (char_length(body) between 1 and 1000)` | 공고 필수 |
| `choices` | `text[] not null check (array_length(choices,1) = 4)` | 공고 필수. 섞기 전 순서 |
| `correct_choice` | `int not null check (correct_choice between 1 and 4)` | 공고 필수. 섞기 전 번호 |
| `approved` | `boolean not null default false` | 공고 필수 |
| `criterion` | `text` | 추가. 판단 기준(R51) |
| `evidence` | `text` | 추가. 근거 문장(R52) |
| `evidence_source` | `text` | 추가. 근거의 출처(R53) |
| `created_at` | `timestamptz not null default now()` | 추가 |

- 이유: 판단 기준·근거·출처를 문항과 같은 행에 둠. 승인 검사(R51~R54)가 한 행만 읽어 끝나므로 검사 로직이 단순해지고 누락될 여지가 줄어듦
- 이유: `approved`의 기본값을 `false`로 둠. 손으로 넣은 문항이든 AI 초안이든 저장하면 초안이 되어야 함(R10). 기본값이 초안이면 "승인된 채로 저장되는" 실수가 구조적으로 불가능함

#### `qz_attempts`

| 열 | 형 | 설명 |
|---|---|---|
| `id` | `uuid` PK | 공고 필수 |
| `contest_id` | `uuid not null references qz_contests(id)` | 공고 필수 |
| `player_id` | `uuid not null references qz_profiles(user_id)` | 공고 필수 |
| `started_at` | `timestamptz not null default now()` | 공고 필수 |
| `submitted_at` | `timestamptz` | 공고 필수. `null`이면 미제출 |
| `score` | `int` | 공고 필수. 미제출이면 `null` |
| `late` | `boolean not null default false` | 추가. 지각 제출(R22, R23) |
| `leave_count` | `int not null default 0` | 추가. 화면 이탈 횟수(R30) |
| `question_order` | `uuid[] not null` | 추가. 섞은 문항 순서(R29) |
| `choice_order` | `jsonb not null` | 추가. 문항별 선택지 순서(R29) |
| | `unique (contest_id, player_id)` | **R17, R18** |

- 이유: `unique (contest_id, player_id)`가 1인 1회 응시의 핵심임. 함수에서 중복을 검사하더라도, 동시에 두 요청이 들어오면 검사와 삽입 사이에 틈이 생김(race). 유일 제약은 그 틈에서도 두 번째 삽입을 반드시 실패시킴
- 이유: 섞은 순서를 **응시 행에 저장**함. 섞기를 조회할 때마다 다시 하면 새로 고칠 때 순서가 바뀌어 R20(같은 응시를 이어 풀기)을 어김. 또 제출된 선택지 번호를 섞기 전 번호로 되돌릴 기준이 필요함
- `choice_order` 모양: `{"<question_id>": [3,1,4,2], ...}` — 보이는 자리마다 섞기 전 선택지 번호를 적음

#### `qz_responses`

| 열 | 형 | 설명 |
|---|---|---|
| `attempt_id` | `uuid not null references qz_attempts(id) on delete cascade` | 공고 필수 |
| `question_id` | `uuid not null references qz_questions(id)` | 공고 필수 |
| `choice` | `int not null check (choice between 1 and 4)` | 공고 필수. 섞기 전 번호 |
| | `primary key (attempt_id, question_id)` | 한 문항에 한 답 |

- 이유: `(attempt_id, question_id)`를 PK로 두어 한 문항에 답이 두 개 들어갈 수 없게 함

#### `qz_ai_calls` (추가)

| 열 | 형 | 설명 |
|---|---|---|
| `id` | `bigint` PK `generated always as identity` | |
| `contest_id` | `uuid not null references qz_contests(id) on delete cascade` | |
| `user_id` | `uuid not null` | 누른 사람 |
| `called_at` | `timestamptz not null default now()` | |

- 이유: AI 호출 횟수 제한(S5)을 **DB에 기록**해야 정확함. Vercel은 요청마다 다른 서버 인스턴스에서 실행될 수 있어 메모리 카운터는 쉽게 우회됨
- 이유: 호출 기록 자체가 보고서에 쓸 근거가 됨(채점 프로그램이 1회만 누르는지 확인)

### 2.2 섞기 전 번호를 쓰는 까닭

- 공고 2.7.3항은 `correct_choice`와 `qz_responses.choice`를 **섞기 전 출제자가 넣은 순서의 번호**로 정의함
- 따라서 브라우저는 보이는 자리 번호로 답을 보내고, 서버 함수가 `choice_order`로 섞기 전 번호로 되돌려 저장함
- 이유: 저장된 값의 뜻이 섞기와 무관해짐. 채점(R26)과 정답 비교(R37)가 `choice = correct_choice` 한 줄로 끝나고, 섞기 버그가 점수에 번지지 않음

## 3. 접근 제한 설계

### 3.1 바탕 원칙

- 모든 `qz_` 테이블에 `enable row level security`
- `anon`, `authenticated`에서 **insert/update/delete 권한을 revoke**
- `select`는 꼭 필요한 것만 정책으로 허용
- 쓰기는 모두 `security definer` 함수로만

```sql
-- 설계 스케치
alter table qz_profiles         enable row level security;
alter table qz_contests         enable row level security;
alter table qz_contest_sources  enable row level security;
alter table qz_questions        enable row level security;
alter table qz_attempts         enable row level security;
alter table qz_responses        enable row level security;
alter table qz_ai_calls         enable row level security;

revoke insert, update, delete on all tables in schema public from anon, authenticated;
```

- 이유: RLS만 켜고 권한을 그대로 두면, insert 정책이 없는 테이블은 막히지만 **정책을 하나 잘못 쓰면 바로 열림.** 권한 자체를 거두면 정책 실수가 쓰기로 이어지지 않음. 두 겹으로 막음
- 이유: RLS를 켜지 않은 `qz_` 테이블이 하나라도 있으면 publishable 키로 그 테이블 전체가 읽힘(S2). 테이블을 더할 때마다 RLS를 켜는 것을 `db/schema.sql` 점검 항목으로 둠

### 3.2 테이블별 select 정책

| 테이블 | 누가 select | 정책(설계) | 이유 |
|---|---|---|---|
| `qz_contests` | **누구나**(`anon` 포함) | `using (true)` | 외부인이 대회 목록과 대회 화면을 봐야 함(R3, R44, R59). 이 테이블에는 비밀이 없음 — 이름·시각·출제자 번호뿐 |
| `qz_questions` | **그 대회 출제자만** | `using (exists (select 1 from qz_contests c where c.id = contest_id and c.setter_id = auth.uid()))` | 행에 `correct_choice`가 있음. 정답 공개 시각 전에는 출제자 말고 누구도 정답을 볼 수 없음(R34). 응시자에게는 이 테이블을 열지 않고 함수로 선별해 줌 |
| `qz_contest_sources` | **그 대회 출제자만** | 위와 같음 | 자료에 근거 문장이 그대로 있어 답이 드러남 |
| `qz_attempts` | **본인 것만** | `using (player_id = auth.uid())` | 남의 응시(점수·시각)를 볼 수 없어야 함(R38, R39). 출제자의 응시 목록은 함수로 줌 |
| `qz_responses` | **본인 것만** | `using (exists (select 1 from qz_attempts a where a.id = attempt_id and a.player_id = auth.uid()))` | 남의 답안은 정답 공개 뒤에도 볼 수 없음(R38) |
| `qz_profiles` | **본인 행만** | `using (user_id = auth.uid())` | 남의 이메일·역할을 모아 볼 수 없게 함(S3). 순위표에 필요한 `display_name`은 함수가 선별해 줌 |
| `qz_ai_calls` | 아무도 | 정책 없음 | 화면에 쓸 일이 없음. 함수만 씀 |

- 주의: `qz_questions`를 응시자에게 열지 않으므로, 정답 공개 시각 뒤 자기 답안 화면에 정답을 보일 때도 함수(`qz_my_answers`)를 씀
- 이유: "정답 공개 뒤에는 열어도 된다"는 정책을 쓰면 시각 판단이 정책에 들어가 검증이 어려워짐. **시각 판단은 함수 한 곳에만** 둠

### 3.3 왜 쓰기를 전부 `security definer` 함수로 하는가

```sql
-- 모든 쓰기 함수의 공통 머리
create or replace function qz_xxx(...)
returns ...
language plpgsql
security definer
set search_path = public
as $$ ... $$;
```

- 이유: 규칙 검사(로그인 여부, 역할, 대회 소유자, 서버 시각)를 **한 줄의 경로**로 모음. 브라우저가 어떤 요청을 꾸며 보내도 같은 검사를 지남
- 이유: `now()`를 함수 안에서 호출하므로 시간은 항상 서버 시각임(R25). 브라우저가 보낸 시각을 쓰지 않음
- 이유: `security definer`는 함수 소유자 권한으로 실행되므로, 테이블 쓰기 권한을 사용자 역할에서 모두 거둬도 함수는 동작함. "쓰기는 함수로만"이 구조적으로 성립함
- 이유: `set search_path = public`을 붙임. 이것이 없으면 호출자가 `search_path`를 바꿔 같은 이름의 가짜 테이블·함수를 앞세워 `security definer` 권한으로 실행시킬 수 있음(권한 상승). Supabase 린터도 이를 경고함

### 3.4 함수 실행 권한

```sql
revoke execute on all functions in schema public from public;
grant execute on function qz_leaderboard(uuid)      to anon, authenticated;
grant execute on function qz_contest_summary(uuid)  to anon, authenticated;
grant execute on function qz_register(text, text)   to authenticated;
-- 그 밖의 모든 함수: to authenticated
```

- 이유: `public`은 모든 역할을 포함하므로, 함수를 만들면 기본적으로 누구나 실행할 수 있음. 먼저 거두고 필요한 역할에만 줌
- 이유: 순위표(R44)와 대회 요약만 `anon`에게 줌. 외부인이 할 수 있는 일은 공고 2.1절의 3가지뿐임(R3)
- 이유: 함수 안에서 `auth.uid() is null`도 함께 검사함. grant를 잘못 주어도 로그인 검사가 한 겹 더 막음

### 3.5 secret 키를 쓰지 않는다

- 앱은 Supabase **secret 키(옛 service_role)를 쓰지 않음.** 서버 환경 변수 가운데 비밀은 `OPENROUTER_API_KEY` 하나임

| 환경 변수 | 비밀 | 쓰는 곳 |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | 아님 | 브라우저·서버 |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` (publishable) | 아님 | 브라우저·서버 |
| `OPENROUTER_API_KEY` | **비밀** | 서버 액션만 |
| `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA` | 아님 | `build-sha`(R66) |
| `NEXT_PUBLIC_SUBMITTER` | 아님 | `submitter`(R67) |

- 이유: secret 키는 RLS를 모두 무시함. 코드에 한 번이라도 쓰면 그 경로가 새 허점이 되고, 실수로 브라우저로 내려가면 저장소 전체가 열림. **아예 쓰지 않는 것이 가장 확실한 방어임**
- 이유: 비밀이 하나뿐이면 S1 점검이 단순해짐 — 브라우저로 내려간 코드에 `OPENROUTER_API_KEY`가 없는지만 보면 됨
- `.env*`는 `.gitignore`에 넣음. 공고 3.2절 3번(키를 커밋 기록에 올리면 총점 −5점) 때문임

## 4. 함수 목록

### 4.1 쓰기 함수

| 함수 | 하는 일 | 함수 안의 검사 |
|---|---|---|
| `qz_register(display_name, role)` | 역할과 표시 이름을 **한 번만** 등록 | 로그인 확인 / `role in ('setter','player')` / `qz_profiles`에 내 행이 이미 있으면 거부(R4) / 길이 검사 |
| `qz_create_contest(title, starts_at, ends_at)` | 대회 개최 | 로그인 / 내 `role = 'setter'`(R7) / `starts_at > now()`(R12) / 길이 6분~24시간(R13) / 제목 길이 |
| `qz_save_source(contest_id, source_text)` | 자료 저장(upsert) | 로그인 / 내가 그 대회 출제자(R8) / `now() < starts_at`(R16) / 길이 ≤ 20000 |
| `qz_save_question(contest_id, body, choices, correct_choice, criterion, evidence, evidence_source, source_text)` | 초안 저장 + 자료 동시 저장 | 로그인 / 소유자 / `now() < starts_at` / 선택지 4개 / `correct_choice` 1~4 / 길이 검사. `approved = false`로 저장(R10) |
| `qz_update_question(question_id, ...)` | 초안 수정 | 로그인 / 소유자 / `now() < starts_at`(R16) / 승인된 문항이면 거부 |
| `qz_delete_question(question_id)` | 초안 삭제 | 로그인 / 소유자 / `now() < starts_at`(R16) |
| `qz_approve_question(question_id)` | 승인 | 로그인 / 소유자 / `now() < starts_at`(R16) / **승인 검사 4가지(R51~R55)** |
| `qz_unapprove_question(question_id)` | 승인 취소 | 로그인 / 소유자 / `now() < starts_at`(R16) |
| `qz_start_attempt(contest_id)` | 응시 시작 + 섞기 저장 | 로그인 / 내 `role = 'player'`(R6) / `starts_at <= now() < ends_at`(R14) / 승인 문항 5~20개(R15) / 같은 대회 응시 기록 없음(R17, R18) |
| `qz_save_answer(attempt_id, question_id, display)` | 제출 전 답 임시 저장 | 로그인 / 내 응시 / `submitted_at is null`(R19) / 그 응시의 문항만 / 보이는 자리 번호 1~4를 섞기 전 번호로 환원. R20의 「이어 풀 때 고른 답 유지」에 필요해 더함 |
| `qz_record_leave(attempt_id)` | 이탈 횟수 +1 | 로그인 / 내 응시 / `submitted_at is null`(제출 뒤에는 세지 않음) |
| `qz_submit_answers(attempt_id, answers)` | 제출·채점 | 로그인 / 내 응시 / `submitted_at is null`(R19) / 그 응시의 문항만 / 선택지 1~4 / 지각 판정(R22, R23) |

### 4.2 읽기 함수 (선별해 전송)

| 함수 | 주는 것 | 안 주는 것 | 실행 권한 |
|---|---|---|---|
| `qz_contest_summary(contest_id)` | 제목, `starts_at`, `ends_at`, 승인 문항 수, 정답 공개 시각 | 문항, 정답, 자료 | `anon`, `authenticated` |
| `qz_get_attempt(contest_id)` | 내 응시의 문항(섞은 순서), 선택지(섞은 순서), 남은 시간, 내 이탈 횟수, 이미 낸 답 | **`correct_choice` 없음** | `authenticated` |
| `qz_my_answers(contest_id)` | 내 점수, 문항마다 내가 고른 선택지 | **정답 공개 전에는 정답·정오 없음**(R36) | `authenticated` |
| `qz_leaderboard(contest_id)` | 순위, `display_name`, 점수, 걸린 시간(초) | **이메일·`user_id` 없음**(R42, S3) | `anon`, `authenticated` |
| `qz_contest_attempts(contest_id)` | 응시마다 `display_name`, 점수, 제출 상태, `leave_count` | 답안 내용 | `authenticated`(함수 안에서 소유자만) |

- 이유: 읽기 함수도 `security definer`로 둠. 응시자는 `qz_questions`에 select 권한이 없으므로, 함수가 소유자 권한으로 읽어 **정답 열을 떼고** 돌려줌. 이것이 강의 7장 방식(선별해 전송)의 구현임
- 이유: "안 주는 것" 칸을 설계 단계에서 명시함. 화면에서 가리는 것이 아니라 **응답에 담지 않는 것**이 규칙을 지키는 방법임. 응답에 담으면 개발자 도구로 그대로 보임
- `qz_get_attempt`는 응시 화면에 들어올 때마다 호출됨. 이미 응시가 있으면 그 응시를 돌려주므로 R20(이어 풀기)이 자동으로 성립함

## 5. 규칙 구현

### 5.1 역할과 응시 자격

- 응시는 `qz_profiles.role = 'player'`인 사용자만 함
- 출제자는 **어느 대회에도** 응시하지 않음(자기 대회를 포함)
- 이유: 공고 2.1절은 출제자에게 자기 대회 응시만 금지함(R6). 그러나 역할 자체로 막는 편이 검사 한 줄로 끝나고, 출제자가 남의 대회에 응시해 순위표에 섞이는 일도 없어짐. 공고가 출제자에게 응시 권한을 준 대목이 없으므로 더 좁게 막는 쪽이 안전함
- 역할은 `qz_register`로 한 번만 정하고 바꿀 수 없음(R4, R5)
  - 이유: 변경을 "화면에서 숨기기"로 막으면 직접 요청으로 뚫림. 함수가 기존 행의 존재를 확인해 거부하고, update 권한 자체가 없으므로 다른 경로도 없음

### 5.2 응시 시작 `qz_start_attempt`

검사 순서(하나라도 어긋나면 `result`에 「막힘: …」):

1. 로그인했는가 (`auth.uid() is not null`)
2. 내 `role = 'player'`인가 (R6)
3. `starts_at <= now() < ends_at`인가 (R14)
4. 그 대회의 `approved = true` 문항 수가 **5 이상 20 이하**인가 (R15)
5. `qz_attempts`에 `(contest_id, player_id)` 행이 없는가 (R17, R18)

통과하면 한 트랜잭션에서:

- 승인 문항 id를 모아 **섞어** `question_order`에 저장
- 문항마다 선택지 자리 순서 `[1..4]`를 **섞어** `choice_order`에 저장
- `started_at = now()`로 행을 삽입

- 이유: 섞기를 시작 시점에 한 번만 하고 저장함. 조회할 때마다 섞으면 새로 고칠 때 순서가 바뀌어 R20을 어기고, 응시자가 새로 고침을 반복해 쉬운 배치를 고르는 조작도 가능해짐
- 이유: 4번 검사를 시작 시점에 둠. 시작 시각이 지나면 승인이 바뀔 수 없으므로(R16) 응시 중에 조건이 깨질 일이 없음
- 이어 풀기: 응시 화면은 `qz_get_attempt`를 호출하며, 행이 이미 있으면 저장된 순서로 같은 응시를 돌려줌(R20). 새 응시를 만드는 경로는 `qz_start_attempt`뿐임

### 5.3 제출 `qz_submit_answers`

1. 로그인 / 내 응시인가 / `submitted_at is null`인가 (R19)
2. `submitted_at = now()`
3. **지각 판정**: `submitted_at > started_at + interval '5 minutes'` 이면 `late = true`, `score = 0` (R22, R23)
4. 지각이 아니면 `score` = `choice = correct_choice`인 답의 수 (R26)
5. 답안은 **그 응시의 `question_order`에 있는 문항에만** 저장. 보이는 자리 번호를 `choice_order`로 되돌려 섞기 전 번호로 저장
6. 결과를 돌려줌: 지각이면 「지각」, 아니면 「제출」 (R62)

- 이유: 제한 시간을 **제출 시점에 서버가 판정**함(R25). 브라우저 타이머는 안내용일 뿐이며, 타이머를 멈추거나 시계를 조작해도 결과가 바뀌지 않음
- 이유: 지각을 거부하지 않고 접수함. 공고 2.2절 5번이 "접수하되 지각으로 기록"하라고 함. 거부하면 기본 기능 시험에서 실패로 잡힘
- 이유: `submitted_at`을 먼저 박고 채점함. 중간에 실패해도 한 트랜잭션이므로 "제출됐지만 점수가 없는" 상태가 남지 않음
- 이유: 종료 시각(`ends_at`)을 제출 조건에 넣지 않음. 공고 2.2절 5번은 종료 시각이 지나도 제한 시간 안이면 제출할 수 있다고 함(R24). 조건을 넣으면 이 규칙을 어김
- 답안 없이 낸 문항은 행을 만들지 않음. 미응답은 오답과 같게 점수에 더해지지 않음

### 5.4 정답 공개 시각

```sql
-- 한 곳에만 정의
create or replace function qz_reveal_at(p_contest_id uuid)
returns timestamptz language sql stable as $$
  select ends_at + interval '5 minutes' from qz_contests where id = p_contest_id;
$$;
```

- 정답 공개 시각 = `ends_at + 5분` (R34)
- `qz_my_answers`는 `now() < qz_reveal_at(...)`이면 **정답과 정오를 응답에 담지 않음**(R36)
- `qz_get_attempt`는 공개 시각과 무관하게 정답을 담지 않음
- 이유: 공개 시각 계산을 함수 하나로 모음. 여러 곳에서 `ends_at + 5분`을 반복해 쓰면 한 곳만 틀려도 정답이 일찍 새어 나감
- 이유: 응답에 담지 않음으로 숨김. "화면에서 가리기"는 개발자 도구와 직접 요청에 모두 뚫림(S2)

### 5.5 순위표 `qz_leaderboard`

```sql
-- 설계 스케치
select rank() over (order by a.score desc, floor(extract(epoch from (a.submitted_at - a.started_at))) asc) as rank,
       p.display_name as name,
       a.score,
       floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed
from qz_attempts a
join qz_profiles p on p.user_id = a.player_id
where a.contest_id = p_contest_id
  and a.submitted_at is not null
  and a.late = false
order by rank, name;
```

- `late = false`이고 `submitted_at`이 있는 응시만 (R40)
- 순위표가 주는 값은 순위, `display_name`, 점수, 걸린 시간 4가지뿐임(R41). 그 밖의 열은 select 목록에 넣지 않음
- 점수 내림차순, 걸린 시간(초, `floor`) 오름차순 (R27, R28)
- `rank()`를 씀 — 같은 점수·같은 시간이면 같은 순위, 다음 순위는 인원만큼 건너뜀 (R43)
- 이유: `rank()`가 공고의 「순위 1, 1, 3」 규칙과 정확히 같게 동작함. `dense_rank()`는 1, 1, 2가 되어 규칙을 어김
- 이유: 정렬 기준에도 `floor`를 쓴 초 단위 값을 넣음. 밀리초로 정렬하면 화면에 같은 초로 보이는 두 사람의 순위가 갈려 R43과 어긋남
- 이유: 이메일과 `user_id`를 select 목록에 넣지 않음(R42, S3)
- `rank`, `score`, `elapsed`는 숫자만 넣어 화면에 그림(R65). 「점」, 「초」 같은 글자는 표 머리글에만 둠

### 5.6 대회 개최와 시작 뒤 잠금

- 개최: 출제자만, `starts_at > now()`, 길이 6분~24시간 (R7, R12, R13)
- `starts_at`이 지나면 문항·자료·시각의 **추가·수정·삭제·승인·승인 취소를 모두 막음** (R16)
  - 해당 함수: `qz_save_source`, `qz_save_question`, `qz_update_question`, `qz_delete_question`, `qz_approve_question`, `qz_unapprove_question`, (시각 수정 함수를 둘 경우) `qz_update_contest`
  - 모두 같은 보조 함수로 검사: `qz_assert_before_start(contest_id)`
- 이유: 잠금 검사를 보조 함수 하나로 모음. 함수를 새로 더할 때 이 한 줄을 넣는 것만 기억하면 되고, 빠뜨린 함수를 찾기도 쉬움
- 이유: 자료도 함께 잠금. 자료가 근거 문장의 판정 기준이므로(R52), 시작 뒤 자료를 바꾸면 이미 승인된 문항의 근거가 뒤집힘
- 화면에서는 시작 뒤 해당 단추를 숨김(R46). 그래도 직접 요청은 함수가 막음(R47)

### 5.7 승인 검사 `qz_approve_question` (공고 2.5절 3번)

함수 안에서 아래 4가지를 모두 검사하고, 하나라도 어긋나면 승인하지 않고 `result`에 「막힘: …」을 보여 줌.

| 검사 | 방법 | 규칙 |
|---|---|---|
| 최상급 표현 | 본문 **또는 선택지 4개** 가운데 「가장」, 「최초」, 「최고」, 「제일」, 「최대」, 「최소」가 있으면 `criterion`이 비어 있지 않아야 함 | R51 |
| 근거 문장 | `evidence`가 비어 있지 않고, **저장된 자료(`qz_contest_sources.source_text`)에 그대로 들어 있어야** 함. 비교 전에 양쪽의 연속 공백을 하나로 정리하고 앞뒤 공백을 제거 | R52 |
| 근거의 출처 | `evidence_source`가 비어 있지 않아야 함 | R53 |
| 선택지 중복 | 4개가 서로 달라야 함. 앞뒤 공백을 제거하고 대소문자를 무시해 비교 | R54 |

```sql
-- 공백 정리 보조 함수
create or replace function qz_norm(t text)
returns text language sql immutable as $$
  select btrim(regexp_replace(coalesce(t,''), '\s+', ' ', 'g'));
$$;
-- 근거 문장 검사: position(qz_norm(evidence) in qz_norm(source_text)) > 0
-- 선택지 중복 검사: (select count(distinct lower(qz_norm(c))) from unnest(choices) c) = 4
```

- 이유: 검사를 **승인 함수 안에** 둠. 화면에서만 검사하면 직접 요청으로 승인할 수 있고, 공고 3.1.1항의 허점 점검이 바로 이런 경로를 봄
- 이유: 최상급 표현을 선택지에서도 찾음. 공고는 「최상급 표현이 든 문항」이라고 하며, 선택지도 문항의 일부임. 본문만 보면 「다음 중 가장 큰 것은?」을 선택지에 숨긴 문항이 통과함
- 이유: 공백을 정리해 비교함. 자료를 붙여 넣으면 줄바꿈과 연속 공백이 섞이므로, 글자 그대로 비교하면 실제로 자료에 있는 문장도 "없다"고 판정됨. 반대로 공백을 모두 지우면 서로 다른 문장이 같다고 판정될 수 있어, **공백을 하나로 줄이는** 중간 방식을 씀
- 이유: 선택지 비교에서 대소문자를 무시함. 「Seoul」과 「seoul」은 응시자에게 같은 선택지로 읽힘
- 이유: 자료가 저장되어 있지 않으면 근거 문장 검사가 성립하지 않으므로 승인을 거부함. 이것이 5.9절(문항 저장 때 자료 동시 저장)의 까닭임
- 검사는 손으로 넣은 초안과 AI 초안을 구별하지 않음(R55)

### 5.8 화면 이탈 기록

- 세는 쪽: 브라우저. `visibilitychange`(`document.hidden === true`)와 `window`의 `blur`를 **함께** 봄
- 중복 방지: 모듈 안에 `away` 상태를 두고, `away === false`일 때만 1 올리고 `away = true`로 바꿈. `visibilitychange`(보임)와 `focus`에서 `away = false`로 되돌림
- 서버: `qz_record_leave(attempt_id)`가 `leave_count = leave_count + 1`. `submitted_at is null`일 때만 셈
- 응시자에게 응시 화면에서 자기 횟수를 보여 줌(R33), 출제자는 응시 목록에서 봄(R32)
- 이탈을 막지 않음(R31)
- 이유: 두 사건을 함께 보는 까닭은 각각 놓치는 경우가 있기 때문임. 다른 탭으로 옮기면 `visibilitychange`가 뜨지만, 같은 화면에 뜬 다른 창(메모장, 메신저)으로 옮기면 `blur`만 뜸
- 이유: 한 번 벗어난 것을 한 번만 세는 까닭은 두 사건이 **동시에** 뜨는 경우가 흔해 한 번 이탈이 2로 기록되기 때문임. 횟수가 출제자의 판단 근거이므로(공고 2.2절 8번) 부풀면 엉뚱한 응시자를 의심하게 됨
- 이유: 제출 뒤에 세지 않는 까닭은 제출 뒤 화면을 떠나는 것이 정상 동작이고, 이를 세면 성실히 제출한 사람의 횟수가 올라가기 때문임
- 한계(보고서에 적을 것): 이탈 횟수는 브라우저가 보고하는 값이므로 응시자가 호출을 막으면 줄일 수 있음. 공고 2.2절 8번은 "기록하여 출제자가 볼 수 있게" 하라고만 요구하고 점수에 쓰지 않으므로(R31) 설계상 받아들임

### 5.9 문항 저장과 자료 저장

- `question-save`를 누르면 `source-text` 칸에 글이 있을 때 **자료도 함께 저장**함 (`qz_save_question`의 `source_text` 인자)
- `source-save` 단추도 따로 둠 (`qz_save_source`)
- 이유: 공고 2.6.4항은 `source-save`가 "자료가 대회 개최나 문항 저장과 함께 저장되면 없어도 됨"이라고 함. 즉 **채점 프로그램이 `source-save`를 누르지 않을 수 있음.** 공고 2.6.10항의 채점 흐름도 "양식 1개에 문항을 채워 저장한 뒤 승인"뿐이고 자료 저장 단계가 없음
- 이유: 자료가 저장되지 않으면 근거 문장 검사(R52)가 실패해 승인이 막히고, 승인이 막히면 응시·제출·순위표·허점 점검이 전부 실패함(공고 3.1.1항 "관련된 기본 기능이 동작할 때만 막은 것으로 간주"). **이 한 가지 설계가 앱 점수 대부분을 좌우함**
- 이유: 그래도 `source-save`를 함께 두는 까닭은 자료만 고칠 때 쓰이고, 공고 표지 목록에 있어 두는 편이 안전하기 때문임

### 5.10 입력 길이 제한

화면(`maxLength`)과 서버 함수와 DB 제약, **세 곳에서** 검사함.

| 입력 | 상한 |
|---|---|
| 대회 이름 `contest-title` | 100자 |
| 문항 본문 `question-body` | 1000자 |
| 선택지 `question-choice-1`~`-4` | 200자 |
| 판단 기준 `question-criterion` | 300자 |
| 근거 문장 `question-evidence` | 500자 |
| 근거의 출처 `question-evidence-source` | 300자 |
| 자료 `source-text` | 20000자 |
| 표시 이름 `display_name` | 30자 |

- 이유: 화면 검사만으로는 직접 요청을 막지 못함. 서버 함수가 실제 방어선이고, DB 제약은 함수에 버그가 있을 때의 마지막 방어선임
- 이유: 자료 상한(20000자)이 AI 호출 비용의 상한을 정함(S5). 자료 길이를 제한하지 않으면 한 번 호출로 큰 비용이 나감
- `docs/PRD.md` S4 표는 본문을 처음 500자로 적었음. 설계 단계에서 **1000자로 올림** — 근거 문장을 포함한 지문형 문항을 넣을 수 있게 함. PRD 쪽 숫자를 이 표에 맞춰 고쳤음(미결 사항 1번 해결)

## 6. 시각 처리

### 6.1 시간대가 없는 입력은 한국 시각으로 해석

- 채점 프로그램은 `contest-starts`, `contest-ends`에 한국 시각을 넣음(공고 2.6.10항)
  - `datetime-local` 칸이면 `2026-12-15T09:00` (시간대 없음)
  - 글 칸이면 `2026-12-15T09:00:00+09:00` (시간대 있음)
- 서버 액션에서 받은 문자열을 이렇게 처리함
  - `+09:00`, `Z` 같은 시간대 표시가 **있으면** 그대로 해석
  - **없으면** `+09:00`을 붙여 해석

```js
// 설계 스케치
function toInstant(raw) {
  const s = String(raw).trim();
  const hasZone = /(Z|[+-]\d{2}:?\d{2})$/.test(s);
  return new Date(hasZone ? s : `${s}:00+09:00`.replace(/:\d{2}:00\+09:00$/, ':00+09:00'));
}
```

- 이유: **Vercel 서버의 시간대는 UTC임.** 시간대 없는 문자열을 그대로 `new Date()`에 넣으면 서버가 UTC로 해석해 실제보다 9시간 늦은 시각이 됨. 그러면 `2026-12-15T09:00`에 시작하도록 넣은 대회가 한국 시각 18:00에 시작하는 것으로 저장되어, 채점 프로그램이 응시를 시작할 수 없고 기본 기능과 규칙 준수가 연쇄로 실패함
- 이유: 시간대가 있으면 손대지 않음. 두 형식을 모두 받아야 하므로(공고 2.6.10항) 조건으로 갈라 처리함
- `starts_at`, `ends_at`은 `timestamptz`로 저장함. 저장된 값은 시점 자체이므로 서버 시간대와 무관해짐

### 6.2 화면 표시는 Asia/Seoul

```js
new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', dateStyle: 'medium', timeStyle: 'short' })
```

- 이유: 서버 컴포넌트에서 그리면 서버 시간대(UTC)로 표시됨. 시간대를 못 박아야 응시자와 출제자가 보는 시각이 한국 시각으로 일치함
- 남은 시간은 서버가 준 `만료 시점`을 기준으로 브라우저가 세며, 판정은 쓰지 않음(R25)

## 7. AI 초안

- 호출 위치: **서버 액션**에서 오픈라우터 호출
- 호출 전 검사
  1. 로그인했고 내 `role = 'setter'`인가
  2. 내가 그 대회의 출제자인가 (R8)
  3. `now() < starts_at`인가 (R16)
  4. 자료가 있고 길이 상한 안인가
  5. 호출 횟수 상한 안인가 — `qz_ai_quota(contest_id)`가 `qz_ai_calls`를 보고 판단하고 기록함
- 시간 제한: **20초** (`AbortController`)
- 결과: 문항 초안을 `approved = false`로 저장 (R10)
- 실패·초과: `result`에 「실패: …」와 **손으로 넣는 칸 안내**를 보여 줌 (R50, R62)

| 상한(안) | 값 | 이유 |
|---|---|---|
| 대회당 총 호출 | 30회 | 채점 프로그램은 채점마다 1회만 누름(공고 2.5절 2번). 30회면 개발 중 시험에도 넉넉하고 비용 상한이 생김 |
| 사용자당 분당 호출 | 3회 | 단추 연타와 자동 요청을 막음 |

- 이유: 호출을 서버 액션에만 둠. 브라우저에서 호출하면 `OPENROUTER_API_KEY`가 내려가 S1을 어기고, 공고 3.2절 3번(총점 −5점)에도 걸릴 수 있음
- 이유: 20초 제한을 두는 까닭은 오픈라우터가 응답하지 않을 때 화면이 멈춘 채 남지 않게 하기 위함임. 제한에 걸리면 실패로 처리해 손 입력 안내로 넘어가므로, 기본 기능 ⑧(초안이 생기거나 실패를 알림)은 어느 쪽이든 통과함
- 이유: 상한 초과도 실패와 같은 안내(`result`)로 보여 줌. 공고 2.4절은 막힘을 「막힘」으로 보이라고 하지만, 2.6.4항은 AI 초안 실패를 「실패」로 보이라고 함. **`ai-draft` 단추의 결과는 「실패」로 통일**해 채점 프로그램이 기대하는 글자와 맞춤
- 이유: 저장은 `qz_save_question`을 그대로 씀. AI 결과라고 다른 경로로 저장하면 승인 검사를 비껴갈 틈이 생김

## 8. 화면과 `data-testid` 배치

### 8.1 화면 목록

| # | 화면 | 경로 | 볼 수 있는 사람 |
|---|---|---|---|
| 1 | 첫 화면 | `/` | 모두 |
| 2 | 로그인 | `/login` | 외부인 |
| 3 | 역할 선택 | `/role` | 역할 없는 로그인 사용자 |
| 4 | 대회 개최 | `/contests/new` | 출제자 |
| 5 | 대회 화면 | `/contests/[id]` | 모두 |
| 6 | 응시 화면 | `/contests/[id]/attempt` | 그 응시의 응시자 |
| 7 | 내 답안 | `/contests/[id]/my-answers` | 그 응시의 응시자 |
| 8 | 순위표 | `/contests/[id]/leaderboard` | 모두 |
| 9 | 응시 목록 | `/contests/[id]/attempts` | 그 대회의 출제자 |

### 8.2 표지 배치표 (R57, R58)

| 표지 | 두는 화면 | 위치·조건 |
|---|---|---|
| `login-email` | 1, 2 | 로그인하지 않은 상태의 로그인 칸 |
| `login-password` | 1, 2 | 같음 |
| `login-submit` | 1, 2 | 같음 |
| `login-github` | 1, 2 | 누르면 깃허브 인증으로 이동, 인증 뒤 배포 주소로 복귀(R79) |
| `logout` | 공통 머리 | 로그인한 모든 화면 |
| `contest-link` | 1 | 첫 화면 대회 목록의 대회마다 1개 |
| `contest-new` | 1 | 출제자에게만. 개최 칸은 화면 4에 있으므로 링크로 둠 |
| `contest-title` | 4 | |
| `contest-starts` | 4 | `datetime-local` |
| `contest-ends` | 4 | `datetime-local` |
| `contest-save` | 4 | |
| `source-text` | 5 | 그 대회 출제자에게만, 시작 전에만 |
| `source-save` | 5 | 같음 |
| `ai-draft` | 5 | 같음. 누르면 `source-text`의 자료로 초안(R81) |
| `question-body` | 5 | 같음 |
| `question-choice-1` | 5 | 같음 |
| `question-choice-2` | 5 | 같음 |
| `question-choice-3` | 5 | 같음 |
| `question-choice-4` | 5 | 같음 |
| `question-correct` | 5 | 같음. 1~4 중 고름 |
| `question-criterion` | 5 | 같음 |
| `question-evidence` | 5 | 같음 |
| `question-evidence-source` | 5 | 같음 |
| `question-save` | 5 | 같음. 자료도 함께 저장(5.9절) |
| `question-approve` | 5 | **초안마다 1개.** 승인된 문항에는 두지 않음(R60). 승인 취소는 `question-unapprove` |
| `start-attempt` | 5 | 응시자에게만. **이어 풀기 단추에는 붙이지 않음**(R61) — 이어 풀기는 `resume-attempt` |
| `my-answers-link` | 5 | 응시자에게만. 내 답안은 화면 7에 있으므로 링크로 둠 |
| `leaderboard-link` | 5 | 순위표를 화면 5에도 넣고 화면 8에도 두며, 링크도 함께 둠 |
| `attempt-question` | 6 | 문항마다 1개, **보이는 순서대로**(R80) |
| `answer-choice` | 6 | 문항마다 4개(R80) |
| `submit-answers` | 6 | |
| `result` | 5, 6 | **한 화면에 1개만.** 공통 알림 영역 |
| `my-answers` | 7 | |
| `my-score` | 7 | `my-answers` 안 |
| `my-answer-row` | 7 | 문항마다 1행. 공개 전에는 정오 관련 글 금지(R63) |
| `my-choice` | 7 | `my-answer-row` 안 |
| `correct-choice` | 7 | `my-answer-row` 안, **공개 시각 뒤에만**(R64) |
| `leaderboard-row` | 5, 8 | 행마다 1개 |
| `rank`, `name`, `score`, `elapsed` | 5, 8 | `leaderboard-row` 안. 숫자만(R65) |
| `leave-count` | 9 | 응시마다 1개 |
| `build-sha` | 공통 바닥 | 모든 화면. 비로그인 첫 화면 포함(R66, R67) |
| `submitter` | 공통 바닥 | 같음 |

- 이유: `result`를 한 화면에 1개만 두는 까닭은 채점 프로그램이 이 표지로 결과 글자를 읽기 때문임. 2개가 있으면 어느 것을 읽을지 정해지지 않아 결과가 채점마다 달라질 수 있음(공고 3.2절 5번)
- 이유: 순위표를 화면 5에 넣고 화면 8에도 두는 까닭은 채점 프로그램이 어느 경로로 찾아도 통과하게 하려는 것임. 공고 2.6.8항은 둘 중 하나만 요구함
- 이유: 내 답안을 별도 화면(7)으로 가른 까닭은 R63(공개 전 정오 표시 금지)이 걸린 글을 한 화면에 모아 실수 범위를 좁히기 위함임
- 이유: 이어 풀기 단추에 `resume-attempt`라는 **공고에 없는 이름**을 붙임. 공고 2.6.11항의 점검 코드는 이를 「공고에 없는 이름」으로 보고하지만, 2.6절은 "목록에 없는 요소에는 붙이지 않아도 됨"이라고만 하므로 어긋나지 않음. 오타와 구별하기 위해 이 결정을 여기 적어 둠

## 9. 공고·PRD 규칙의 구현 위치

| 규칙 | 구현 위치 |
|---|---|
| R1, R2 | `qz_register` 역할 / 화면 1·5의 역할별 분기 |
| R3 | `anon` grant 범위(3.4절), `qz_contests` 정책, `qz_leaderboard`·`qz_contest_summary`만 공개 |
| R4, R5 | `qz_register`(기존 행 있으면 거부), `qz_profiles.role` update 권한 없음 |
| R6 | `qz_start_attempt`의 `role = 'player'` 검사 |
| R7 | `qz_create_contest`, `qz_save_question`의 역할 검사 |
| R8 | 모든 쓰기 함수의 소유자 검사(`setter_id = auth.uid()`) |
| R9 | `qz_start_attempt`가 `approved = true`만 담음 |
| R10 | `qz_questions.approved` 기본값 `false`, 저장 함수가 승인하지 않음 |
| R11 | 화면 5, `qz_contest_summary` |
| R12, R13 | `qz_create_contest` 검사 + `qz_contests` check 제약 |
| R14, R15 | `qz_start_attempt` 검사 2·3·4번 |
| R16 | `qz_assert_before_start`를 쓰는 6개 함수(5.6절) |
| R17, R18 | `qz_attempts` 유일 제약 + `qz_start_attempt` 검사 |
| R19 | `qz_submit_answers`의 `submitted_at is null` 검사, `qz_responses` update 권한 없음 |
| R20 | `qz_get_attempt`가 기존 응시를 돌려줌, 섞은 순서를 저장해 둠 |
| R21~R24 | `qz_submit_answers` 3번(지각 판정), 조건에 `ends_at`을 넣지 않음 |
| R25 | 모든 함수가 `now()`를 씀. 브라우저 시각 미사용 |
| R26~R28 | `qz_submit_answers` 4번, `qz_leaderboard`의 `floor(...)` |
| R29 | `qz_start_attempt`의 섞기, `question_order`·`choice_order` |
| R30~R33 | `qz_record_leave`, `qz_attempts.leave_count`, 화면 6·9 |
| R34, R36, R37 | `qz_reveal_at`, `qz_my_answers`의 분기 |
| R35 | `qz_my_answers`가 점수는 항상 줌 |
| R38, R39 | `qz_attempts`·`qz_responses` 본인 정책, `qz_contest_attempts`는 소유자만 |
| R40~R44 | `qz_leaderboard`(5.5절), `anon` grant |
| R45 | update/delete 권한 없음 + 쓰기 함수에 해당 경로 없음 |
| R46 | 화면에서 숨김·비활성·「막힘」 표시 |
| R47 | 모든 함수의 검사 + RLS + 권한 revoke |
| R48, R81 | 화면 5 `ai-draft` → 서버 액션 |
| R49, R50 | 화면 5 손 입력 양식, 실패 시 `result`「실패」 |
| R51~R55 | `qz_approve_question`(5.7절) |
| R56 | `qz_questions`의 3개 열 + `qz_contest_sources` |
| R57~R67, R79~R81 | 8.2절 배치표 |
| R68 | 6.1절 `toInstant` |
| R69 | 화면 5의 한 양식에서 저장→승인, 자료 동시 저장(5.9절) |
| R70, R71 | 1절 구성, 1.2절 |
| R72 | 3.5절 환경 변수 표 |
| R73 | 화면 1·2의 `login-github`와 이메일·비밀번호 로그인 |
| R74 | `db/schema.sql`로 내보냄 |
| R75~R78 | 2절 스키마, `README.md`에 변경 명시 |
| S1 | 3.5절 |
| S2 | 3.1~3.4절 전체 |
| S3 | `qz_profiles` 본인 정책, `qz_leaderboard` select 목록 |
| S4 | 5.10절 |
| S5 | 7절, `qz_ai_calls` |
| S6 | 모든 함수의 `auth.uid()` 검사, `set search_path` |

## 10. 미결 사항

1. ~~`docs/PRD.md` S4의 본문 길이 500자를 1000자로 맞춰 고칠 것 (5.10절)~~ → 해결. PRD S4 표를 1000자로 고쳤음
2. 대회 시각 수정 함수(`qz_update_contest`)를 둘지 결정할 것. 공고는 시작 전 수정을 금지하지 않으므로 두는 쪽이 자연스럽지만, 두면 R16 잠금 검사 지점이 하나 늘어남
3. 깃허브 로그인의 복귀 주소(callback URL)를 Supabase와 깃허브 OAuth 앱 양쪽에 배포 주소로 설정할 것. 로컬 주소만 넣으면 배포 앱에서만 깨짐(R79)
4. `display_name`을 깃허브 로그인 사용자에게 어떻게 받을지 정할 것(역할 선택 화면에서 함께 받는 방안)
5. 채점용 계정 5개(공고 4.2절 1번)를 만드는 절차를 `docs/PLAN.md`에 넣을 것
6. 시험 항목은 `docs/TEST-PLAN.md`에 옮김. R1~R81과 S1~S6을 항목으로 하고, S2는 `curl` + publishable 키로 직접 요청해 확인함
