# 공정한 온라인 퀴즈 대회 웹 앱

출제자가 퀴즈 대회를 개최하고, 응시자가 제한 시간 안에 문항을 풀고, 앱이 순위표를 보여 주는
웹 앱이다. 2026학년도 기말 과제로 만들었다.

- 제출자: 1970 이현지
- 공고: `docs/기말 과제 공고 261126.md`
- 이 README는 공고 4.2절 2번이 요구하는 것(앱 주소, 쓰는 법, 접근 제한 방식, 바꾼 DB 구조,
  문서 경로)을 담는다.

## 앱 주소

| 항목 | 주소 |
|---|---|
| **배포 앱** | **https://quiz-contest-rho.vercel.app** |
| Supabase 프로젝트 | 과제 칸으로 제출한다(공고 4.1절 3번). 저장소에는 적지 않는다 |

- 채점은 위 배포 앱 주소로 한다. 깃허브 로그인의 복귀 주소도 이 주소다.
- `https://quiz-contest-test-1970.vercel.app`은 같은 배포본을 가리키는 **시험용 별칭**이다.
  보고서의 증거 캡처와 `report/evidence/EVIDENCE.md`가 이 주소를 쓴 곳이 있다.
- 화면 맨 아래에 `build-sha`(커밋 앞 7자리)와 `submitter`를 두어, 로그인하지 않아도 어느 판이
  올라가 있는지 보인다.

## 쓰는 법

### 출제자

1. 첫 화면에서 로그인한 뒤(깃허브 로그인 또는 이메일·비밀번호), 역할 선택 화면에서 **출제자**를
   고른다. 역할은 한 번 정하면 바꿀 수 없다.
2. 첫 화면의 「대회 개최」로 대회 이름과 시작·종료 시각을 넣어 저장한다. 시각에 시간대 표시가
   없으면 한국 시각으로 읽는다. 대회 길이는 6분 이상 24시간 이하다.
3. 대회 화면에서 자료를 붙여 넣고 「AI 초안」을 누르거나 문항을 손으로 넣은 뒤, 판단 기준·근거
   문장·근거의 출처를 채워 **승인**한다. 시작 시각이 지나면 문항과 자료를 더 고칠 수 없고,
   그 뒤에는 응시 목록에서 응시자마다 점수·지각 여부·제출 시각·화면을 벗어난 횟수를 본다.

### 응시자

1. 로그인한 뒤 역할 선택 화면에서 **응시자**를 고른다.
2. 첫 화면의 대회 목록에서 대회로 들어가 「응시 시작」을 누른다. 승인 문항이 5~20개이고 시작
   시각이 지난 대회에만 응시할 수 있다. 한 대회에 한 번만 응시하고, 제한 시간은 5분이다.
   중간에 나갔다 오면 「이어 풀기」로 돌아온다.
3. 답을 고르고 제출하면 점수를 바로 본다. 제한 시간을 넘겨 내면 접수는 되지만 0점이고 순위표에
   들지 않는다. 문항별 정답은 **대회 종료 시각 + 5분**이 지난 뒤에 보인다. 응시 화면을 벗어난
   횟수는 기록되어 출제자에게 보인다.

### 외부인 (로그인하지 않은 사람)

1. 첫 화면에서 대회 목록을 본다.
2. 대회 링크로 대회 화면에 들어간다.
3. 순위표를 본다. 로그인 없이 볼 수 있는 것은 이 세 가지뿐이다. 내 답안과 응시 화면은
   로그인 화면으로 돌려보낸다.

## 접근 제한 방식

**2가지 방식을 함께 쓴다** (공고 2.7.1항).

| 방식 | 이 앱에서 하는 일 |
|---|---|
| 강의 7장 방식 | 서버 컴포넌트·서버 액션과 Postgres 함수가 사용자에게 필요한 것만 골라 응답에 담는다 |
| 강의 8장 방식 | Supabase 로그인과 RLS, 테이블·시퀀스·함수 권한 |

### 왜 함께 쓰는가

publishable 키는 공고 4.1절 3번에 따라 제출하므로 **공개된 값**이다. 누구나 그 키로 Supabase에
직접 요청할 수 있다고 전제해야 한다. 앱 화면을 거치지 않은 요청도 규칙을 어길 수 없어야 하므로,
RLS와 권한이 바닥을 막고 그 위에서 서버 함수가 응답 모양을 정한다. 한 겹만 쓰면 다음이 뚫린다.

- 7장 방식만 쓰면: 화면은 가려도 publishable 키로 테이블을 직접 읽어 정답과 남의 답안을 받는다.
- 8장 방식만 쓰면: 정책을 하나 잘못 쓰는 순간 쓰기나 읽기가 열린다.

### 쓰기 (모두 함수로만)

- 역할 등록, 대회 개최, 자료 저장, 문항 추가·수정·삭제, 승인·승인 취소, 응시 시작, 이탈 기록,
  답안 제출을 모두 `security definer` 함수로만 한다. 테이블에 직접 insert/update/delete 하는
  코드는 앱에 없다.
- 쓰기·읽기 함수 21개에 `security definer`와 `set search_path = public`을 함께 붙여 권한
  상승을 막는다. 보조 함수 3개(`qz_ok`, `qz_blocked`, `qz_norm`)는 `security definer`가
  아니고 `anon`·`authenticated`가 부를 수도 없다.
- 함수 안에서 `auth.uid()`, 역할, 대회 소유자, 서버 시각 `now()`를 검사한다. 시각 판정에
  브라우저가 보낸 값은 쓰지 않는다.
- `anon`·`authenticated`에는 모든 `qz_` 테이블의 insert/update/delete 권한이 없고, 시퀀스
  권한도 거두었다. 쓰기 정책(insert·update·delete)은 하나도 만들지 않았다.

### 읽기 (RLS와 함수로 선별)

- 모든 `qz_` 테이블에 RLS를 켠다. 정책은 select만 있고, 본인 행이나 자기 대회로 좁힌다.
- 정답, 남의 답안, 이메일은 **화면에서 가리지 않고 응답에서 뺀다.** 개발자 도구나 직접 요청으로도
  보이지 않는다.
- 외부인이 보는 순위표는 테이블을 읽지 않고 `qz_leaderboard` 함수가 이름·점수·걸린 시간만
  돌려준다.
- 적용 뒤 점검 쿼리를 `db/schema.sql` 10절에 두었다(RLS, 테이블 권한, 시퀀스 권한, 정책 목록,
  함수의 `security definer`와 실행 권한).

### 비밀 값

- 앱은 Supabase **secret 키(옛 service_role 키)를 쓰지 않는다.** publishable 키만 쓴다.
- 서버 환경 변수 가운데 비밀은 `OPENROUTER_API_KEY` 하나이고, 서버 액션에서만 읽는다.
  브라우저에서 AI를 직접 부르지 않는다.

## DB 구조 (공고 2.7.3항에서 더하거나 바꾼 것)

공고 2.7.3항의 테이블 5개와 그 열 이름은 **그대로 쓴다.** 아래를 더했고, 옮기거나 지운 열은
없다. `qz_profiles`의 `role`도 그 테이블에 그대로 있다. 자세한 정의는 `db/schema.sql`과
`docs/DESIGN.md` 2절에 있다.

### 더한 테이블 2개

| 테이블 | 열 | 쓰임과 까닭 |
|---|---|---|
| `qz_contest_sources` | `contest_id` uuid (PK), `source_text` text, `updated_at` timestamptz | 대회의 자료(붙여 넣은 글). `qz_contests`에 열로 두면 「대회 목록은 누구나 읽기」 정책에 자료가 딸려 나간다. 자료에는 근거 문장이 그대로 있어 답이 드러나므로 테이블을 나누어 출제자만 읽게 했다 |
| `qz_ai_calls` | `id` bigint generated always as identity (PK), `contest_id` uuid, `user_id` uuid, `called_at` timestamptz | AI 초안 호출 기록. 호출 상한(대회당 30회, 사용자당 분당 3회)을 DB에 적어야 서버 인스턴스가 여러 개여도 정확하다. 이 테이블은 정책도 권한도 주지 않아 앱 밖에서는 읽을 수 없다 |

### 더한 열

| 테이블 | 더한 열 | 쓰임 |
|---|---|---|
| `qz_profiles` | `created_at` timestamptz | 만든 시각 |
| `qz_contests` | `created_at` timestamptz | 만든 시각 |
| `qz_questions` | `criterion` text, `evidence` text, `evidence_source` text, `created_at` timestamptz | 판단 기준, 근거 문장, 근거의 출처(공고 2.5절 4번이 DB에 저장하라고 한 것), 만든 시각 |
| `qz_attempts` | `late` boolean, `leave_count` int, `question_order` uuid[], `choice_order` jsonb | 지각 제출 여부, 응시 화면을 벗어난 횟수, 이 응시에 보여 줄 문항 순서, 문항마다 섞은 선택지 순서 |
| `qz_responses` | (더한 열 없음) | |

- 문항과 선택지 순서를 응시마다 섞으므로, 섞은 순서를 `qz_attempts`에 적어 두고 채점할 때
  원래 번호로 되돌린다. `qz_questions.correct_choice`와 `qz_responses.choice`는 공고대로
  **섞기 전 번호**를 쓴다.

### DB 정의 파일

| 파일 | 무엇 |
|---|---|
| `db/schema.sql` | **마감 판의 DB 정의**(공고 2.7.2항). 2026-12-12에 **Supabase MCP로 지금 DB에서 내보낸 것**이다. 테이블과 열·제약·인덱스·RLS·정책·테이블 권한·시퀀스 권한·함수·함수 실행 권한을 1~9절에 담고, 손으로 적은 점검 쿼리를 10절에 담았다. `qz_`로 시작하지 않는 것은 넣지 않았다 |
| `db/functions.sql` | **함수 원본.** `qz_` 함수 24개의 정의와 실행 권한, 함수 점검 쿼리(9절). 24개 가운데 21개가 `security definer`이고, 나머지 3개(`qz_ok`, `qz_blocked`, `qz_norm`)는 응답 모양을 만들거나 글을 다듬는 보조 함수여서 `security definer`가 아니다 |

## 문서 경로

모두 공고 3.3절 2번의 **기본 경로**에 두었다.

| 문서 | 경로 |
|---|---|
| 공고 | `docs/기말 과제 공고 261126.md` |
| PRD (규칙 R1~R81, 보안 수칙 S1~S6) | `docs/PRD.md` |
| 설계 | `docs/DESIGN.md` |
| 구현 계획 | `docs/PLAN.md` |
| 시험 계획 | `docs/TEST-PLAN.md` |
| 커스텀 명령어 | `.claude/commands/` (`rules-check`, `testids`, `evidence`) |
| 서브에이전트 | `.claude/agents/` (`security-reviewer`, `rules-tester`) |
| 스킬 | `.claude/skills/` (`evidence-log`) |
| 클로드에게 준 작업 규칙 | `CLAUDE.md` |
| 보고서와 증거 | `report/`, `report/evidence/EVIDENCE.md` |
| DB 정의·함수 | `db/schema.sql`, `db/functions.sql` |

## 환경 변수

| 변수 | 비밀 | 쓰는 곳 |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | 아님 | 브라우저·서버 |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | 아님(publishable 키) | 브라우저·서버 |
| `OPENROUTER_API_KEY` | **비밀** | 서버 액션만 |
| `OPENROUTER_MODEL` | 아님 | 서버 액션만 |
| `NEXT_PUBLIC_SITE_URL` | 아님 | 깃허브 로그인 복귀 주소 |
| `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA` | 아님 | 화면 아래 `build-sha` |
| `NEXT_PUBLIC_SUBMITTER` | 아님 | 화면 아래 `submitter` |

- 비밀 값은 Vercel의 환경 변수와 로컬 `.env.local`에만 둔다. `.env*`는 `.gitignore`에 넣어
  저장소에 넣지 않는다. 비밀 값에 `NEXT_PUBLIC_` 접두어를 붙이지 않는다.
- Vercel 함수 지역은 `vercel.json`에서 `sin1`(싱가포르)로 맞추었다. Supabase 프로젝트가
  `ap-southeast-1`이어서, 기본값 `iad1`에서는 로그인 한 번에 6초가 걸렸다.

## 만든 것

Next.js 16 App Router(JavaScript), Supabase(Postgres·Auth), Vercel 배포, 오픈라우터로 AI 초안.
