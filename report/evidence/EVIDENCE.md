# 증거 기록

공고 3.3절 5번이 요구하는 증거 가·나·다를 사례마다 쌓는다.
절차는 `.claude/skills/evidence-log/SKILL.md`를 따른다.

---

## 사례 1. `db/schema.sql` 5.2 점검 쿼리가 RLS 상태를 잘못 보여 준다

- 틀린 곳: `db/schema.sql` 5.2 (고치기 전 391~397행) — RLS 점검 쿼리와 그 주석 「기대: 7행 모두 relrowsecurity = true」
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
