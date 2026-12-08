---
description: 화면 파일의 data-testid를 공고 2.6절 목록과 대조한다
argument-hint: [점검할 경로. 비우면 app/ 전체]
allowed-tools: Bash, Read, Grep, Glob
---

화면 코드의 `data-testid`를 공고 2.6절의 45개 목록과 대조한다.

대상: $ARGUMENTS (비어 있으면 `app/` 전체)

## 할 일

1. 코드에서 쓰인 표지를 모은다.

```
grep -rho 'data-testid="[^"]*"' app/ | sed 's/.*="//; s/"//' | sort -u
```

2. 공고 2.6절의 45개(`CLAUDE.md` 3.4절 목록)와 양쪽으로 대조한다.

- **공고에 있는데 코드에 없는 것**: 어느 화면에 있어야 하는지 `docs/DESIGN.md` 8.2절로 가린다. 조건부로만 필요한 것(`contest-new`, `source-save`, `my-answers-link`, `leaderboard-link`)은 그 조건을 적는다
- **코드에 있는데 공고에 없는 것**: 오타인지 의도한 것인지 가린다. 의도한 이름은 `resume-attempt`와 `question-unapprove` 둘뿐이다. 그 밖은 오타로 본다

3. 아래 규칙을 어긴 곳이 없는지 본다.

- `result`가 한 화면에 2개 이상 그려질 수 있는가
- `question-approve`가 승인된 문항에도 붙는가
- `start-attempt`가 이어 풀기 단추에도 붙는가
- `rank`·`score`·`elapsed`에 숫자 말고 다른 글자가 들어가는가
- `build-sha`·`submitter`가 로그인하지 않은 첫 화면에도 그려지는가
- `attempt-question`이 보이는 순서대로 붙는가

## 보고 형식

| 구분 | 표지 | 화면 | 처리 |
|---|---|---|---|
| 없음 | | | |
| 오타 의심 | | | |
| 규칙 위반 | | | |

- 이 명령은 **코드만** 본다. 배포 앱에서 실제로 그려지는지는 공고 2.6.11항의 콘솔 점검 코드로 따로 확인해야 한다고 알린다
