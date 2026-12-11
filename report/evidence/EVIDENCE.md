# 증거 기록

공고 3.3절 5번이 요구하는 증거 가·나·다를 사례마다 쌓는다.
절차는 `.claude/skills/evidence-log/SKILL.md`를 따른다.

---

## 사례 1. `db/schema.sql` 5.2 점검 쿼리가 RLS 상태를 잘못 보여 준다

- 틀린 곳: `db/schema.sql` 5.2 (고치기 전 391~397행) — RLS 점검 쿼리와 그 주석 「기대: 7행 모두 relrowsecurity = true」
- 절 번호: 그 뒤 `db/schema.sql`을 Supabase MCP로 내보낸 판으로 갱신해 이 쿼리는 **마감 판에서 10.2절**에 있다.
  아래 「가」~「다」의 5.2는 모두 갱신 전 판의 절 번호다.
- 어긴 규칙: **없음(해당 없음)**. 아래 「가-2」에 적은 까닭으로 공고 2장 규칙을 어긴 코드는 아니다.
  S2(publishable 키로 직접 요청해도 규칙을 못 어기게 하기)의 **자체 점검 수단**이 틀린 경우다.
  DB 상태 자체는 S2를 지키고 있다(보통 테이블 7개 모두 RLS 켜짐).

### 가. 클로드가 틀렸다는 증거

- 틀린 판 커밋: `26b1523` (2026-12-09 03:11:00 +0900, `feat(db): 테이블·제약·RLS·권한·정책 (db/schema.sql)`)
  - 이 커밋에 5.2 쿼리와 「기대: 7행」 주석이 함께 들어 있다.
- MCP 세션: Claude Code (Opus 5), 2026-12-09. Supabase MCP로 `db/schema.sql`·`db/functions.sql`을
  프로젝트 `ikrfvznpqrpuepvhrjch`에 적용하고 점검 쿼리를 실행한 세션.

### 가-2. 규칙을 알린 곳

- **해당 없음.** 이 사례는 공고 2장의 규칙을 어긴 코드나 접근 정책이 아니다.
  5.2는 공고가 요구한 것이 아니라(공고 2.7.2항은 `db/schema.sql`에 테이블·제약·정책을 담으라고만 한다)
  내가 확인용으로 더한 쿼리이고, 그 쿼리의 결과 해석이 틀렸다.
- 따라서 이 사례는 공고 3.3절 5번의 「규칙을 어긴 사례」로는 점수가 되지 않을 수 있다.
  그래도 기록은 남긴다. 꾸미지 않고 실제로 찾아 고친 것이기 때문이다.

### 나. 직접 확인한 결과

- 방법: Supabase MCP `execute_sql` (프로젝트 `ikrfvznpqrpuepvhrjch`)
- 고치기 전 판: `git log -1 --oneline` →

```
62e42d2 chore: .mcp.json으로 Playwright MCP를 프로젝트에 연결
```

- `db/schema.sql` 5.2를 원문 그대로 실행한 결과 — **25행**이 나왔다(기대는 7행):

```
table_name                   | rls_on
-----------------------------+-------
qz_ai_calls                  | true
qz_ai_calls_contest_idx      | false
qz_ai_calls_id_seq           | false
qz_ai_calls_pkey             | false
qz_ai_calls_user_idx         | false
qz_attempts                  | true
qz_attempts_board_idx        | false
qz_attempts_contest_idx      | false
qz_attempts_once             | false
qz_attempts_pkey             | false
qz_attempts_player_idx       | false
qz_contest_sources           | true
qz_contest_sources_pkey      | false
qz_contests                  | true
qz_contests_pkey             | false
qz_contests_setter_idx       | false
qz_contests_starts_at_idx    | false
qz_profiles                  | true
qz_profiles_pkey             | false
qz_questions                 | true
qz_questions_approved_idx    | false
qz_questions_contest_idx     | false
qz_questions_pkey            | false
qz_responses                 | true
qz_responses_pkey            | false
```

- 같은 쿼리의 행 수를 세어 본 결과 (서버 시각 포함):

```sql
select now() as server_now,
       count(*) as 돌려준_행수,
       count(*) filter (where relrowsecurity) as rls_true_행수,
       count(*) filter (where not relrowsecurity) as rls_false_행수
from pg_class
where relnamespace = 'public'::regnamespace
  and relname like 'qz!_%' escape '!';
```

```
server_now                     | 돌려준_행수 | rls_true_행수 | rls_false_행수
-------------------------------+-------------+---------------+----------------
2026-12-09 15:23:00.675554+00  | 25          | 7             | 18
```

- 무엇이 틀렸는가: `pg_class`에는 테이블만 있지 않다. 색인(`relkind='i'`), 제약이 만든 색인,
  시퀀스(`relkind='S'`)도 이름이 `qz_`로 시작하므로 함께 잡힌다. 그것들의 `relrowsecurity`는
  언제나 `false`다. 그래서 이 쿼리를 그대로 보면 **「RLS가 꺼진 것이 18개 있다」고 잘못 읽게 된다.**
  S2를 지켰는지 확인하려고 만든 쿼리가 거꾸로 못 지킨 것처럼 보여 준다.
- `relkind = 'r'`을 더해 보통 테이블로 좁히면 기대대로 7행이다:

```
qz_ai_calls        | true
qz_attempts        | true
qz_contest_sources | true
qz_contests        | true
qz_profiles        | true
qz_questions       | true
qz_responses       | true
```

### 다. 고친 증거

- 고치기 전 상태를 남긴 커밋: `80b068e` (`wip: schema.sql 5.2 점검 쿼리가 색인·제약까지 집어 25행을 돌려줌 (증거용)`)
- 고친 커밋: `159327e` (`fix(db): schema.sql 5.2 점검 쿼리를 relkind='r'로 좁힘`)
- 고친 내용: 5.2 쿼리에 `and relkind = 'r'`을 더하고, 왜 그 조건이 필요한지 주석에 적었다.
- 고친 뒤 Supabase MCP `execute_sql`로 같은 쿼리를 다시 실행한 결과 — **7행, 모두 `true`**:

```
table_name         | rls_on
-------------------+-------
qz_ai_calls        | true
qz_attempts        | true
qz_contest_sources | true
qz_contests        | true
qz_profiles        | true
qz_questions       | true
qz_responses       | true
```

주석의 「기대: 7행 모두 relrowsecurity = true」와 같아졌다.

### 남은 것 (이 사례에서 확인하지 못한 것)

- 5.1(`information_schema.tables`)도 뷰를 함께 집을 수 있다. 지금은 `qz_` 뷰가 없어
  7행으로 맞지만, 뒤에 뷰를 더하면 같은 종류의 오해가 생긴다. 이번에는 고치지 않았다.
- DB 상태가 S2를 지키는지는 **설정만** 확인했다(RLS 켜짐, 쓰기 권한 0, 정책 6개).
  publishable 키로 `curl` 직접 요청을 보내 실제로 거부되는지는 아직 확인하지 않았다.
  PRD S2의 「자체 점검 방법」이 요구하는 것은 그 `curl` 확인이다.

---

## 사례 2. `qz_approve_question`이 공고에 없는 「승인 20개」 상한을 두었다

- 틀린 곳: `db/functions.sql` `qz_approve_question` (고치기 전 474~479행)
- 어긴 규칙: **R15** (공고 2.2절 3번 하위3)

R15는 승인 문항 수로 **응시 시작**을 제한한다. 그런데 이 함수는 21번째 **승인** 자체를
막았다. 공고에 없는 제한을 더한 것이다. 채점 프로그램이 문항을 21개 승인하려 하면
승인 단계에서 먼저 막혀, 정작 확인해야 할 「응시 시작이 막힘」에 이르지 못한다.

### 가. 클로드가 틀렸다는 증거

- 틀린 판 커밋: `9df4c6d` (2026-12-09 03:25:56 +0900, `feat(db): 함수 24개 (db/functions.sql)`)
  - 그 커밋의 `db/functions.sql` 474행 `-- R15 상한: 승인 문항은 20개를 넘을 수 없다`,
    478행 `return qz_blocked('승인 문항은 20개까지임');`
  - 확인 명령: `git show 9df4c6d:db/functions.sql | grep -n "승인 문항은 20개까지임"`
- 주석에 `R15 상한`이라고 적어 두었으므로, R15를 근거로 삼았으나 R15가 제한하는 대상을
  잘못 읽은 것이다.

### 가-2. 규칙을 알린 곳

- 커밋 `890dd1e`의 공고 2.2절 3번 하위3 (공고 파일 99행)

```
   - 그 대회에서 승인한 문항 수가 5개 이상 20개 이하일 때만 응시를 시작할 수 있음
```

「응시를 시작할 수 있음」이다. 승인을 제한하라는 말이 없다.
공고 파일은 2026-12-09 00:53에 커밋 `890dd1e`로 넣었고, 틀린 판 `9df4c6d`는 같은 날
03:25이므로 알린 시각이 더 앞선다.

### 나. 직접 확인한 결과

- 방법: Supabase MCP `execute_sql` (프로젝트 `ikrfvznpqrpuepvhrjch`)
- 고치기 전 판: `git log -1 --oneline` →

```
8e9e42e docs: EVIDENCE.md 사례 1에 고친 증거(다.)와 남은 확인 적음
```

- 시험: 출제자1 계정(`request.jwt.claims`의 `sub`)으로 시험용 대회를 만들고,
  근거·출처를 갖춘 문항 21개를 `qz_save_question`으로 저장한 뒤
  `qz_approve_question`을 1번부터 21번까지 재귀 CTE로 차례로 불렀다.
  (보통 CTE는 함수 호출 순서가 보장되지 않아 몇 번째가 막혔는지 말할 수 없다.)
- 결과: 1~20번은 `승인됨`, **21번째가 막혔다.**

```
몇번째 | ok    | result
-------+-------+----------------------------
     1 | true  | 승인됨
   ...
    20 | true  | 승인됨
    21 | false | 막힘: 승인 문항은 20개까지임
```

- 지우기 전 그 대회의 문항 21개 중 승인은 20개였다(`지우기전_문항수 21`, `지우기전_승인수 20`).

### 다. 고친 증거

- 고친 커밋: `0711e1e` (`fix(db): qz_approve_question의 승인 20개 상한 검사를 뺌`)
- 고친 내용: 상한 검사 블록과 쓰이지 않게 된 `v_approved_n` 선언을 빼고, 왜 두지 않는지
  주석에 적었다. `qz_start_attempt`의 20개 초과 검사는 **그대로 두었다**(R15가 제한하는 곳).
- Supabase MCP로 `qz_approve_question`만 다시 적용한 뒤 확인:

```
승인함수에_상한검사_있음 | 응시시작함수에_20개검사_있음 | security_definer | settings           | 실행권한
-------------------------+------------------------------+------------------+--------------------+--------------------------------------
false                    | true                         | true             | search_path=public | authenticated, postgres, service_role
```

- 같은 시험을 다시 했다. **21개 모두 승인됐다.**

```
몇번째 | ok   | result
-------+------+--------
     1 | true | 승인됨
   ...
    20 | true | 승인됨
    21 | true | 승인됨
```

- 그 대회(승인 21개)에 응시자1로 응시 시작을 시도한 결과 — R15가 응시 시작을 막았다:

```
ok    | result                         | attempt_id | 만들어진_응시수
------+--------------------------------+------------+-----------------
false | 막힘: 승인 문항이 20개 이하여야 함 | (null)     | 0
```

  (응시 시작은 시작 시각이 지나야 하므로 시험용 대회의 `starts_at`을 1분 전,
  `ends_at`을 1시간 뒤로 조정했다. 대회 길이 1시간 1분으로 6분~24시간 제약을 지켰다.)

- 시험 내용은 지웠다. 지운 뒤 `qz_contests` 0, `qz_questions` 0, `qz_contest_sources` 0,
  `qz_attempts` 0, `qz_responses` 0, `qz_ai_calls` 0, `qz_profiles` 5(채점용 계정만 남음).

### 남은 것 (이 사례에서 확인하지 못한 것)

- `docs/PRD.md` 245행이 「한 대회의 문항 수 상한을 두어(승인은 20개까지, R15) 저장 자체도
  과도하게 늘지 않게 함」이라고 적고 있었다. 코드에서 상한을 뺐으므로 맞지 않는 문장이 되어
  함께 고쳤다(승인에는 상한을 두지 않음을 명시). 같은 커밋에서 처리.
  `docs/DESIGN.md` 258행과 `README.md` 21행은 5~20개를 응시 시작에 붙여 두어 손댈 것이 없었다.
- 승인 검사 R51~R54가 실제로 막는지는 아직 확인하지 않았다. 이번 시험은 통과하는 값만 넣었다.
- `docs/PRD.md` 236행은 문항 본문 상한을 500자로 적고 있으나 `db/schema.sql`과
  `db/functions.sql`은 1000자다. 이 사례와 별개의 어긋남이고 아직 고치지 않았다
  (CLAUDE.md 6절에 1000자로 맞추기로 적혀 있다).

---

## 사례 3. `db/schema.sql` 3절이 테이블 권한만 거두고 시퀀스 권한을 남겼다

- 틀린 곳: `db/schema.sql` 3절 (고치기 전 276~298행) — `revoke all on <테이블>`은 7개 모두
  있었으나 `qz_ai_calls.id`(bigserial)가 쓰는 `qz_ai_calls_id_seq`에는 아무 revoke도 없었다
- 어긴 규칙: **없음(해당 없음)**. 공고 2장의 규칙을 어긴 것이 아니다. CLAUDE.md 3.1절이 말하는
  최소 권한(「함수 실행 권한은 public에서 revoke하고 필요한 역할에만 grant한다」)의 취지와 어긋난 것이다
- **악용 경로는 찾지 못했다.** 그래서 「막았다」가 아니라 「쓰지 않는 권한을 거두었다」가 맞는 말이다

### 가. 클로드가 빠뜨렸다는 증거

- 빠뜨린 판 커밋: `72f4280` (`chore: Vercel 함수 지역을 싱가포르(sin1)로 지정`, 맨 위 커밋이었다)
- 확인 명령과 결과:

```
git show 72f4280:db/schema.sql | grep -c -i "sequence"
0
```

- `db/schema.sql` 2절 주석은 「테이블을 더할 때마다 이 목록에 넣는다」, 3절 주석은
  「권한 자체를 거두면 정책 실수가 쓰기로 이어지지 않는다. 두 겹으로 막는다(R47)」라고
  적어 두었다. 그 「두 겹」을 테이블에만 적용하고, 1.7절에서 `bigserial` 열을 만들 때 함께
  생기는 시퀀스에는 적용하지 않았다.

### 가-2. 규칙을 알린 곳

- **해당 없음.** 공고 2장에 시퀀스 권한을 다루는 규칙은 없다. 공고 2.7절이 요구하는 것은
  RLS와 쓰기 제한이고, 그 둘은 지켜져 있었다(사례 3은 그 위에 남은 군더더기다).
- 따라서 이 사례는 공고 3.3절 5번의 「규칙을 어긴 사례」로는 점수가 되지 않을 수 있다. 사례 1과 같다.

### 가-3. 서브에이전트에 맡긴 일과 지적을 받아들인 근거 (공고 3.3절 3번)

- 맡긴 파일: `.claude/agents/security-reviewer.md`
- 맡긴 일: `qz_` 테이블의 정책·테이블 권한·시퀀스 권한·함수 실행 권한과 서버 코드를 공고 2장
  규칙(R1~R81)과 보안 수칙(S1~S6)에 비추어 검토하고, 지적마다 publishable 키와 채점용 계정
  토큰으로 Supabase REST·RPC에 실제 요청을 보내 막히는지 확인해 명령과 응답 원문을 낼 것.
  고치지는 말 것. 그 에이전트에는 DB 도구가 없으므로 RLS·정책·권한·함수 ACL의 지금 상태는
  내가 Supabase MCP로 뽑아 브리프에 담아 주었고, **시퀀스 권한은 「확인되지 않음」으로 알렸다.**
- 그 에이전트의 지적: 낮음 3건 — ① 이 시퀀스 권한 ② 외부인 응답에 `setter_id`가 담김
  ③ 서버 액션이 `error.message`를 그대로 `result`에 담음. 규칙 위반(높음·보통)은 없음.
- **받아들였는지**: ①만 이 커밋에서 받아들여 고쳤다. ②③은 아직 고치지 않았다(남은 것에 적는다).
- **받아들인 근거**: 에이전트의 보고를 그대로 믿지 않고 내가 Supabase MCP로 같은 것을 다시
  조회해 권한이 실제로 있는 것을 보았다(아래 「나」). 또 에이전트가 「DB를 바꾸지 않았다」고
  한 것도 내가 따로 확인했다 — 대회 수 7 그대로, `3f4bc5d1` 자료의 `updated_at`이
  `2026-12-11 16:34:23`(에이전트가 `qz_save_source`를 시도한 17:1x보다 앞), 승인 수 5 그대로,
  응시자3 응시의 `leave_count` 0 그대로, 표시 이름에 `probe`가 들어간 프로필 0건.

### 나. 직접 확인한 결과 (고치기 전)

- 방법: Supabase MCP `execute_sql` (프로젝트 `ikrfvznpqrpuepvhrjch`)
- 고치기 전 판: `git log -1 --oneline` →

```
72f4280 chore: Vercel 함수 지역을 싱가포르(sin1)로 지정
```

- `has_sequence_privilege`로 본 결과 — `anon`과 `authenticated`에 세 권한이 모두 있었다:

```
역할           | select권한 | update권한 | usage권한
---------------+------------+------------+-----------
anon           | true       | true       | true
authenticated  | true       | true       | true
postgres       | true       | true       | true
service_role   | true       | true       | true
```

- `pg_class.relacl` →
  `postgres=rwU/postgres | anon=rwU/postgres | authenticated=rwU/postgres | service_role=rwU/postgres`
- `information_schema.role_usage_grants` → `anon`·`authenticated`·`postgres`·`service_role`에
  `USAGE` 4행. (이 뷰는 usage만 보여 준다. select·update는 보이지 않으므로 이 뷰만으로는
  권한이 다 보이지 않는다.)
- **악용 경로를 찾아본 결과**: publishable 키로 PostgREST에 `nextval`·`setval`을 불러 보았다.

```
POST $SB/rest/v1/rpc/nextval  -H "apikey: $ANON"  -d '{"regclass":"qz_ai_calls_id_seq"}'
{"code":"PGRST202","details":"Searched for the function public.nextval with parameter regclass
 or with a single unnamed json/jsonb parameter, but no matches were found in the schema cache.",
 "hint":null,"message":"Could not find the function public.nextval(regclass) in the schema cache"} [404]
```

  PostgREST는 노출 스키마(`public`)의 함수만 부를 수 있고 `nextval`은 `pg_catalog`에 있다.
  `qz_ai_calls`에는 anon·authenticated의 insert 권한도 없다(3절, 사례 3 이전부터).
  그래서 이 권한으로 실제로 할 수 있는 일은 확인되지 않았다.

### 다. 고친 증거

- 고친 커밋: `8a60455` (`fix(db): qz_ai_calls_id_seq의 anon·authenticated 권한을 거둠`)
- Supabase에 적용한 SQL (MCP `execute_sql`):

```sql
revoke all on sequence public.qz_ai_calls_id_seq from anon, authenticated;
```

- 적용 뒤 같은 조회 — `anon`·`authenticated`가 모두 `false`가 되었다:

```
역할           | select권한 | update권한 | usage권한
---------------+------------+------------+-----------
anon           | false      | false      | false
authenticated  | false      | false      | false
postgres       | true       | true       | true
service_role   | true       | true       | true
```

- `relacl`에서도 사라졌다: `postgres=rwU/postgres | service_role=rwU/postgres`
- `role_usage_grants`의 `anon`·`authenticated` 행수: `0`
- `db/schema.sql` 3.1절에 같은 revoke를, 5.7절에 점검 쿼리를 넣었다(그 뒤 파일을 Supabase MCP로
  내보낸 판으로 갱신해 **마감 판에서는 7절과 10.7절**이다). **점검 쿼리를 실제로
  돌려 보았다**(사례 1이 바로 점검 쿼리가 틀린 사례였으므로):
  - `anon`·`authenticated`로 → **0행** (기대와 같음)
  - 같은 쿼리의 역할만 `postgres`·`service_role`로 바꾸어 → **2행** 나옴.
    즉 「언제나 0행이 나오는 쿼리」가 아니라 권한이 있으면 찾아낸다.

- **AI 초안 단추가 그대로 동작하는지 확인했다.** 시퀀스는 `qz_ai_calls`에 insert할 때 쓰이므로
  이것이 끊기지 않았는지 보아야 한다. 지금 대회 7개가 모두 시작 시각을 지나 R16이 먼저
  막으므로, 출제자1 이름으로 시작 전 대회를 하나 만들어(`qz_create_contest`,
  `6b7539c9-c9e3-4f9b-a19f-45dbbb0c82c7`, 시작 12분 뒤·길이 30분) 시험용 주소
  `https://quiz-contest-test-1970.vercel.app`에서 출제자1로 로그인해 `source-text`에 자료를
  넣고 `ai-draft`를 눌렀다. 화면 `build-sha`는 `72f4280`이었다(배포본은 고치지 않았다).
  - 화면 `result`: `AI 초안을 초안 목록에 넣었습니다. 내용을 확인한 뒤 승인하십시오`
  - `question-approve`(초안 승인 단추) 1개가 생겼다
  - DB 확인: `qz_ai_calls` 행수 1 → **2**, 새 행의 `id`는 **2**(시퀀스가 번호를 내주었다),
    `qz_ai_calls_id_seq`의 `last_value`도 **2**, `called_at` 2026-12-12 02:32:25(한국)
  - 만들어진 초안: 본문 「태양계에서 가장 큰 행성은 무엇인가?」, 선택지 `[수성, 금성, 목성, 토성]`,
    `correct_choice` 3(목성), `approved` false — 넣은 자료에 맞는 내용이다
  - 까닭: `qz_ai_calls`에 insert 하는 것은 `security definer` 함수 `qz_ai_quota`이고,
    그 함수는 소유자(`postgres`) 권한으로 돌므로 호출자의 시퀀스 권한을 쓰지 않는다

### 남은 것 (이 사례에서 확인하지 못한 것)

- 악용 경로를 끝까지 찾지 못했으므로 이 사례는 「뚫린 곳을 막았다」가 아니다. 쓰지 않는 권한을
  거둔 것이다. 보고서에 그렇게 적는다.
- 같은 데이터베이스에 다른 과제의 `tf_*` 시퀀스 4개가 있으나 이 과제와 무관하므로 건드리지 않았다.
- security-reviewer가 지적한 나머지 둘은 아직 고치지 않았다.
  - 외부인에게 `qz_contests.setter_id`가 나간다. `app/contests/[id]/page.js:30`의
    `select('id, title, starts_at, ends_at, setter_id')`에서 받아 43행에서 `isSetter`를
    가리는 데 쓴다. 첫 화면(`app/page.js:37`)은 `setter_id`를 받지 않으므로 손댈 곳은
    대회 화면 한 곳이다. R42는 이메일만 금지하므로 규칙 위반은 아니다.
    (publishable 키로 `qz_contests` 테이블을 직접 읽어도 `setter_id`는 나간다.
    표를 고치려면 화면의 `select`만이 아니라 `qz_contests`의 select 권한 범위를
    함께 손봐야 한다 — 이 사례에서는 하지 않았다.)
  - 서버 액션 7곳이 `error.message`를 그대로 `result`·`e`에 담는다
    (`lib/actions/attempt.js:17,38,71`, `lib/actions/auth.js:35,53,103`, `lib/actions/contest.js:20`).
- 승인 검사 R51~R55가 각각 실제로 막는지는 이 사례에서 확인하지 않았다(에이전트도 하지 못했다).
- 시험으로 만든 대회 `6b7539c9-c9e3-4f9b-a19f-45dbbb0c82c7`과 미승인 초안 1개는 지우지 않고 두었다.

---

## 사례 4. 내보낸 `db/schema.sql`이 빈 DB에서 실행되지 않았다 (제약 순서)

- 틀린 곳: `db/schema.sql` 2절 (고치기 전 92~129행) — 제약을 **테이블 이름 순**으로 적어,
  `qz_ai_calls`의 외래키(93행)가 그것이 참조하는 `qz_contests`의 기본키(108행)보다 먼저 왔다
- 어긴 규칙: **없음(해당 없음)**. 공고 2장의 규칙을 어긴 코드나 접근 정책이 아니다. 다만 공고
  2.7.2항이 「마감 판의 DB 정의는 `db/schema.sql`로 저장소에 넣어야 함」이라고 하므로, 그 파일이
  실행되지 않으면 DB 정의로 쓸 수 없다
- 내가 개수만 맞춰 보고 「내보냈다」고 한 것이 문제였다. 실행은 해 보지 않았다

### 가. 클로드가 틀렸다는 증거

- 틀린 판 커밋: `f20e995` (`chore(db): schema.sql을 Supabase MCP로 내보낸 마감 판으로 갱신`)
- 확인 명령과 결과:

```
git show f20e995:db/schema.sql | sed -n '93p;108p'
alter table public.qz_ai_calls add constraint qz_ai_calls_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE;
alter table public.qz_contests add constraint qz_contests_pkey PRIMARY KEY (id);
```

- 그 커밋을 낼 때 나는 보고에 「이 파일을 빈 데이터베이스에 실제로 적용해 보지는 않았습니다」라고
  적고, 개수 대조(테이블 7, 제약 38, 함수 24 …)만으로 내보내기를 마쳤다고 했다. 개수는 맞았지만
  **순서가 틀렸다.** 개수 대조로는 잡히지 않는 종류의 잘못이다.

### 가-2. 규칙을 알린 곳

- **해당 없음.** 공고 2장에 제약을 적는 순서를 다루는 규칙은 없다. 공고 2.7.2항의 「마감 판의
  DB 정의는 `db/schema.sql`로 저장소에 넣어야 함」 불릿이 이 파일의 쓰임을 정한다.
- 따라서 이 사례는 공고 3.3절 5번의 「규칙을 어긴 사례」로는 점수가 되지 않을 수 있다. 사례 1·3과 같다.

### 나. 직접 확인한 결과 (고치기 전)

- 방법: **저장소 밖 임시 폴더**에서 PGlite(내장 PostgreSQL)로 빈 DB를 만들어 파일을 실행했다.
  - 자리: `%LOCALAPPDATA%\Temp\claude\s\453064960586\scratchpad\pglite-test` (저장소 밖. 커밋하지 않았다)
  - 도구: `@electric-sql/pglite` 0.6.3 →
    `PostgreSQL 19.0 (PGlite 0.6.3) on wasm32-unknown-emscripten`
  - Supabase에만 있는 것은 시험용으로 흉내 냈다(6개 모두 성공):
    `create role anon/authenticated/service_role`, `create schema auth`,
    `auth.users(id uuid primary key, email text)`,
    `auth.uid()`(`request.jwt.claim.sub`를 읽어 uuid로 돌려주는 함수)
  - 달러 인용·홑따옴표·주석을 지나는 쪼개기로 **156문장**을 뽑아 한 문장씩 실행했다(그래야 오류
    줄 번호가 나온다)
- 결과 원문:

```
--- db/schema.sql 실행: 문장 156 개 ---

### 첫 오류
줄 번호 : 93
문장    : alter table public.qz_ai_calls add constraint qz_ai_calls_contest_id_fkey FO
오류 원문: there is no unique constraint matching given keys for referenced table "qz_contests"

여기까지 성공한 문장 수: 8 / 156
```

- 같은 터미널의 `git log -1 --oneline` (고치기 전 상태임이 보인다):

```
f20e995 chore(db): schema.sql을 Supabase MCP로 내보낸 마감 판으로 갱신
```

  `git status --short`는 출력이 없었다(작업 트리 깨끗함).

- **순서가 유일한 문제인지** 따로 보았다. 파일은 건드리지 않고 메모리에서만 순서를 바꿔
  (`create table` 7 → 기본키·고유 제약 8 → 나머지 141) 다시 실행했다:

```
순서를 바꿔 실행한다: create table 7 -> 기본키·고유 제약 8 -> 나머지 141 (모두 156 )
(파일은 바꾸지 않았다. 메모리에서만 순서를 바꿨다.)

성공 156 / 156  오류 0 개
```

### 다. 고친 증거

- 고친 커밋: `c3a39e2` (`fix(db): schema.sql 2절의 제약 순서를 기본키·고유 -> 검사 -> 외래키로 바꿈`)
- 바꾼 것: 2절 92~129행의 **38줄을 옮기기만** 했다. 기본키·고유 8 → 검사 20 → 외래키 10.
  줄의 내용은 하나도 바뀌지 않았다:

```
T=<임시 폴더>   # 저장소를 더럽히지 않으려고 밖에 둔다
git show f20e995:db/schema.sql | sort > "$T/old.sorted"
sort db/schema.sql > "$T/new.sorted"
diff -q "$T/old.sorted" "$T/new.sorted"
  (diff -q: 차이 없음 = 줄의 집합이 같다. 순서만 바뀌었다)

git diff --stat db/schema.sql
 db/schema.sql | 28 ++++++++++++++--------------
 1 file changed, 14 insertions(+), 14 deletions(-)
```

- 고친 뒤 **같은 PGlite 시험을 파일 순서 그대로** 다시 했다:

```
--- db/schema.sql 실행: 문장 156 개 ---
성공: 문장 156 개 모두 실행됨. 오류 없음.

--- 10절 점검 질의가 돌려준 행 수 ---
  줄 1362 행수   7   select table_name
  줄 1376 행수   7   select relname as table_name, relrowsecurity as rls_on
  줄 1390 행수   0   select grantee, table_name, privilege_type
  줄 1400 행수   7   select table_name, grantee, privilege_type
  줄 1410 행수   6   select tablename, policyname, cmd, roles
  줄 1418 행수  23   select table_name, column_name
  줄 1435 행수   0   select c.relname as sequence_name, r.rolname as grantee,
  줄 1454 행수  24   select p.proname,
```

  10절에 적어 둔 기대(7, 7, 0, 7, 6, 23, 0, 24)와 모두 같다.

- **파일로 만든 빈 DB와 배포된 Supabase의 개수 대조** (같은 질의를 양쪽에 돌렸다):

| 항목 | PGlite(파일을 적용한 빈 DB) | Supabase(배포) | 같은가 |
|---|---|---|---|
| 테이블 | 7 | 7 | 같음 |
| 제약 | **73** | **38** | 다름(아래 까닭) |
| 인덱스(제약이 만든 것 제외) | 9 | 9 | 같음 |
| RLS 켜진 테이블 | 7 | 7 | 같음 |
| 정책 | 6 | 6 | 같음 |
| 테이블 권한 행(anon·authenticated) | 7 | 7 | 같음 |
| 시퀀스 | 1 | 1 | 같음 |
| 함수 | 24 | 24 | 같음 |
| `security definer` 함수 | 21 | 21 | 같음 |
| 실행 권한 준 함수 | 18 | 18 | 같음 |
| 시퀀스에 anon·authenticated usage | 0 | 0 | 같음 |

- 제약 73 대 38의 까닭은 **PostgreSQL 판 차이이고 구조 차이가 아니다.** 종류별로 세어 확인했다.

| `contype` | PGlite(PG 19.0) | Supabase(PG 17.11) |
|---|---|---|
| `p` 기본키 | 7 | 7 |
| `u` 고유 | 1 | 1 |
| `c` 검사 | 20 | 20 |
| `f` 외래키 | 10 | 10 |
| `n` not null | **35** | (없음) |
| 합 | 73 | 38 |
| not null 열 수 | 35 | 35 |

  PostgreSQL 18부터 not null을 `pg_constraint`에 담는다. PGlite의 `n` 35개는 양쪽에서 똑같이
  센 not null 열 35개와 정확히 일치한다. 기본키·고유·검사·외래키 네 종류는 양쪽이 같다.

### 남은 것 (이 사례에서 확인하지 못한 것)

- PGlite는 **PostgreSQL 19.0**이고 배포된 Supabase는 **17.11**이다. 판 차이로 가려진 다른
  문제가 남아 있을 수 있다. 같은 판에서 시험하려면 Supabase에 브랜치를 만들어 파일을 돌려야 한다.
- `auth.uid()`는 시험용으로 흉내 낸 함수다. 정책이 실제로 남의 행을 걸러 내는지는 이 시험으로
  확인한 것이 아니다. 그것은 배포된 Supabase에 publishable 키와 채점용 계정 토큰으로 직접
  요청해 확인했다(사례 3 가-3의 security-reviewer 검토).
- 2절의 절 제목은 내보낼 때의 「제약 (기본키, 고유, 외래키, 검사)」 그대로 두었다. 지금 파일의
  순서는 기본키·고유 → 검사 → 외래키이므로 제목의 낱말 순서와 다르다. 「다른 내용은 바꾸지
  말라」는 지시를 따라 손대지 않았다.
- 임시 폴더의 시험 파일(`run.mjs`, `run2.mjs`, `run3.mjs`, `run4.mjs`, `reorder.mjs`,
  `package.json`, `package-lock.json`)은 저장소에 넣지 않았다.
