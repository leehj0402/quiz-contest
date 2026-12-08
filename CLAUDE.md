# CLAUDE.md

이 저장소는 **기말 과제**다. 공고가 모든 판단의 기준이다.

- 공고: `docs/기말 과제 공고 261126.md` (커밋 `890dd1e`)
- 규칙 번호: `docs/PRD.md`의 R1~R81, 보안 수칙 S1~S6
- 설계: `docs/DESIGN.md` / 계획: `docs/PLAN.md` / 시험: `docs/TEST-PLAN.md`
- 마감: **2026-12-14(월) 23:59** / 채점: 12/15~12/16

## 1. 보고할 때 지킬 것 (가장 중요)

이 과제는 **클로드가 만든 결과를 그대로 믿지 않고 직접 확인하는 것**을 가장 크게 평가한다(공고 3.3절). 그래서 보고 방식에 다음을 지킨다.

- **실행하지 않은 확인을 「확인했다」고 쓰지 않는다.** 도구를 실제로 호출한 경우에만 확인했다고 쓴다
- 「막았다」, 「통과했다」, 「동작한다」고 쓸 때는 그 근거(명령과 출력, 화면, 응답 본문)를 함께 제시한다
- 코드를 다시 읽은 것은 확인이 아니다. 실행 결과가 있어야 확인이다
- 확인하지 못한 것은 "확인하지 못했다"고 쓴다. 추측을 단정으로 쓰지 않는다
- 규칙을 어긴 코드나 정책을 만들었다면 숨기지 않고 알린다

## 2. 절대 하지 않을 것

| 금지 | 까닭 |
|---|---|
| Supabase **secret 키**(옛 service_role) 사용 | RLS를 모두 무시함. 앱은 publishable 키만 쓴다 |
| 키·비밀번호를 코드나 커밋에 넣기 | 공고 3.2절 3번, 총점 −5점. 커밋 기록에 남으면 되돌릴 수 없다 |
| `.env*` 커밋 | 같은 이유. `.gitignore`에 넣어 둔다 |
| `NEXT_PUBLIC_` 접두어를 비밀 값에 붙이기 | 브라우저로 내려간다 |
| 브라우저에서 AI(오픈라우터) 직접 호출 | 키가 노출된다. 서버 액션에서만 호출한다 |
| 테이블에 직접 insert/update/delete 하는 코드 | 쓰기는 Postgres 함수로만 한다(3절) |
| 실제 사람(수강생·교수)의 이름·학번을 문항·계정·캡처에 쓰기 | 공고 3.2절 4번, 총점 −3점. 제출자 자신은 예외 |
| 하지 않은 사례를 보고서나 README에 쓰기 | 공고 3.2절 8번, 보고서 −10점/건 |
| 일부러 틀린 코드를 만들어 "찾은 사례"로 꾸미기 | 같은 처리. 절대 하지 않는다 |
| 마감(12/14 23:59) 뒤 기본 브랜치 커밋·배포, Supabase 구조 변경, Vercel 설정 변경, `final` 태그 이동, 이력 덮어쓰기 | 공고 3.2절 1번. 총점 −5점 또는 앱 점수 −11점 |
| 다른 저장소의 커밋 기록 가져오기 | 공고 3.2절 14번, 총점 −3점 |

## 3. 코드를 만들 때 지킬 규칙

### 3.1 쓰기는 Postgres 함수로만

- 모든 쓰기(역할 등록, 대회 개최, 자료 저장, 문항 추가·수정·삭제, 승인·승인 취소, 응시 시작, 이탈 기록, 답안 제출)는 `security definer` 함수로만 한다
- 함수마다 `set search_path = public`을 붙인다(권한 상승 방지)
- 함수 안에서 `auth.uid()`, 역할, 대회 소유자, 서버 시각 `now()`를 검사한다
- 모든 `qz_` 테이블에 RLS를 켠다. `anon`·`authenticated`의 insert/update/delete 권한은 revoke한다
- 함수 실행 권한은 `public`에서 revoke하고 필요한 역할에만 grant한다

### 3.2 숨기려면 응답에 담지 않는다

- 정답, 남의 답안, 이메일은 **화면에서 가리지 않고 응답에서 뺀다.** 화면에서 가린 것은 개발자 도구와 직접 요청에 뚫린다
- publishable 키는 공고 4.1절 3번에 따라 제출하므로 **공개된 값**이다. 누구나 그 키로 Supabase에 직접 요청할 수 있다고 전제한다

### 3.3 시각

- 판정은 **서버 시각 `now()`만** 쓴다. 브라우저가 보낸 시각은 쓰지 않는다
- 시각 입력에 시간대 표시가 없으면 **한국 시각(+09:00)으로 해석**한다. Vercel 서버는 UTC다
- 화면 표시는 `timeZone: 'Asia/Seoul'`로 한다

### 3.4 채점용 표지 `data-testid`

공고 2.6절의 이름을 **글자 하나도 틀리지 않게** 쓴다. 틀리면 채점 프로그램이 멈추고 그 뒤 항목이 전부 실패한다(공고 3.2절 5번).

```
login-email login-password login-submit login-github logout
contest-title contest-starts contest-ends contest-save contest-new
question-body question-choice-1 question-choice-2 question-choice-3 question-choice-4
question-correct question-save source-text source-save ai-draft
question-criterion question-evidence question-evidence-source question-approve
contest-link start-attempt attempt-question answer-choice leave-count submit-answers result
my-answers my-score my-answer-row my-choice correct-choice my-answers-link
leaderboard-row rank name score elapsed leaderboard-link
build-sha submitter
```

- `result`는 **한 화면에 1개만** 둔다. 첫 낱말은 「제출」·「지각」·「막힘」·「실패」
- `question-approve`는 초안에만 둔다. 승인된 문항에는 두지 않는다
- `start-attempt`는 새 응시 단추에만 둔다. 이어 풀기 단추는 `resume-attempt`
- `rank`·`score`·`elapsed`에는 숫자만 넣는다
- `build-sha`와 `submitter`는 **로그인하지 않은 첫 화면에도** 보여야 한다
- 공고에 없는 이름(`resume-attempt`, `question-unapprove`)은 의도한 것이다. 오타가 아니다

### 3.5 자주 틀리는 세 곳

1. **`question-save`가 자료도 함께 저장해야 한다.** 채점 프로그램은 `source-save`를 누르지 않을 수 있다. 자료가 없으면 근거 문장 검사가 실패해 승인→응시→제출→순위표가 모두 막힌다
2. **깃허브 로그인의 복귀 주소는 배포 주소**여야 한다. 로컬 주소만 넣으면 배포 앱에서만 깨진다
3. **지각 제출은 거부하지 않고 접수**한다. `result`에 「지각」, 점수 0, 순위표에서 제외

## 4. 커밋 규칙

- **클로드의 결과에서 틀린 곳을 찾으면 고치기 전에 먼저 커밋한다**: `wip: <무엇이 틀렸는지> (증거용)`
  - 까닭: 고치기 전과 뒤를 커밋으로 비교해야 보고서 증거가 된다(공고 3.3절 5번)
- 단계를 마칠 때마다 커밋한다(공고 3.3절 2번)
- 메시지는 한국어로, `docs:` `feat:` `fix:` `chore:` 접두어를 쓴다
- 커밋 메시지 끝에 다음 줄을 붙인다

```
Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
```

- 커밋 전에 `git status`와 `git diff --cached`로 키가 섞이지 않았는지 본다
- **강제 푸시(`--force`)와 이력 덮어쓰기를 하지 않는다**
- 대화 기록(`session-export-*.zip`)은 저장소에 커밋하지 않는다(공고 4.1절 6번)

## 5. 커스텀 명령어

| 명령어 | 쓰는 때 |
|---|---|
| `/rules-check` | 코드를 바꾼 뒤, 어떤 규칙을 건드렸고 어긴 곳이 없는지 확인 |
| `/testids` | 화면 파일의 `data-testid`를 공고 2.6절 목록과 대조 |
| `/evidence` | 지금 상태를 보고서용 증거 형식으로 정리 |

## 5.1 서브에이전트와 스킬

| 파일 | 쓰는 때 |
|---|---|
| `.claude/agents/security-reviewer.md` | DB 정책·권한·함수와 서버 코드를 규칙·보안 수칙에 비추어 검토(코드는 고치지 않음) |
| `.claude/agents/rules-tester.md` | 배포 앱을 Playwright MCP로 시험하고 결과를 표로 보고 |
| `.claude/skills/evidence-log/SKILL.md` | 클로드 결과가 실제와 다를 때 공고 3.3절 5번 증거 가~다를 모음 |

- 공고 3.3절 3번: 서브에이전트와 스킬 파일을 마감 판에 넣고, **각각에 맡긴 일과 지적을 받아들였는지와 그 근거**를 보고서에 적어야 한다

## 6. 아직 정하지 않은 것

- 배포 주소(Vercel), Supabase 프로젝트 주소
- `docs/PRD.md` S4의 본문 길이 500자 → 1000자로 맞출 것(`docs/DESIGN.md` 10절 1번)
