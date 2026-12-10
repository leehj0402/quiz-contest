// 시각 처리. DESIGN 6절.
//
// 1) 시간대 표시가 없는 입력은 한국 시각(+09:00)으로 읽는다.
//    까닭: Vercel 서버의 시간대는 UTC다. 시간대 없는 문자열을 그대로 new Date()에 넣으면
//          서버가 UTC로 읽어 9시간 늦은 시각이 된다. 그러면 채점 프로그램이 넣은
//          2026-12-15T09:00 대회가 한국 시각 18:00에 시작하는 것으로 저장되어
//          응시를 시작할 수 없고 기본 기능과 규칙 준수가 연쇄로 실패한다(공고 2.6.10항, R68).
// 2) 화면 표시는 timeZone: 'Asia/Seoul'로 못 박는다.
//    까닭: 서버 컴포넌트에서 그리면 서버 시간대(UTC)로 표시된다.

const HAS_ZONE = /(Z|z|[+-]\d{2}:?\d{2})$/;

export function toInstant(raw) {
  const s = String(raw ?? '').trim();
  if (!s) return null;

  if (HAS_ZONE.test(s)) {
    const d = new Date(s);
    return Number.isNaN(d.getTime()) ? null : d;
  }

  // 시간대 표시가 없다 → 한국 시각으로 읽는다
  let body = s.replace(' ', 'T');
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(body)) body += ':00'; // datetime-local 칸
  if (/^\d{4}-\d{2}-\d{2}$/.test(body)) body += 'T00:00:00';
  const d = new Date(`${body}+09:00`);
  return Number.isNaN(d.getTime()) ? null : d;
}

// Postgres 함수에 넘길 값. timestamptz이므로 시점 자체가 전달된다.
export function toInstantISO(raw) {
  const d = toInstant(raw);
  return d ? d.toISOString() : null;
}

const KST = new Intl.DateTimeFormat('ko-KR', {
  timeZone: 'Asia/Seoul',
  dateStyle: 'medium',
  timeStyle: 'short',
});

export function kst(value) {
  if (!value) return '';
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return '';
  return KST.format(d);
}

// datetime-local 칸의 기본값으로 쓸 한국 시각 문자열(YYYY-MM-DDTHH:mm)
export function kstInputValue(value) {
  const d = value ? new Date(value) : new Date();
  if (Number.isNaN(d.getTime())) return '';
  const parts = new Intl.DateTimeFormat('sv-SE', {
    timeZone: 'Asia/Seoul',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).format(d);
  return parts.replace(' ', 'T');
}
