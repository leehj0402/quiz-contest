// 공고 2.6.6항의 result. **한 화면에 1개만** 둔다.
//   까닭: 채점 프로그램이 이 표지로 결과 글자를 읽는다. 2개가 있으면 어느 것을
//         읽을지 정해지지 않아 결과가 채점마다 달라진다(공고 3.2절 5번).
//   첫 낱말은 「제출」·「지각」·「막힘」·「실패」만 쓴다.
export default function Result({ message }) {
  const text = message ? String(message) : '';
  return (
    <p data-testid="result" className={text ? 'result on' : 'result'} role="status">
      {text}
    </p>
  );
}
