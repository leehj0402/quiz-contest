// 화면 3: 역할 선택. 첫 로그인 뒤 qz_profiles 행이 없는 사용자가 온다.
//   역할은 한 번만 정하고 바꿀 수 없다(R4, R5). 검사는 qz_register 함수 안에서 한다.
import { redirect } from 'next/navigation';
import Result from '@/app/_components/Result';
import { getViewer } from '@/lib/viewer';
import { register } from '@/lib/actions/auth';

export const dynamic = 'force-dynamic';

export default async function RolePage({ searchParams }) {
  const sp = await searchParams;
  const { user, profile } = await getViewer();

  if (!user) redirect('/login');
  if (profile) redirect('/');

  return (
    <main>
      <h1>역할과 표시 이름 정하기</h1>

      {/* 금지한 동작은 result에 「막힘: 이유」로 보인다(공고 2.4절) */}
      <Result message={sp?.r ? String(sp.r) : ''} />

      <p className="hint">
        역할은 <strong>한 번 정하면 바꿀 수 없습니다</strong>. 표시 이름은 순위표에 보입니다.
      </p>

      <form action={register} className="card stack">
        <label>
          표시 이름 (1~30자)
          <input name="display_name" type="text" maxLength={30} required />
        </label>

        <fieldset className="stack">
          <legend>역할</legend>
          <label className="row">
            <input type="radio" name="role" value="setter" required /> 출제자 — 대회를 열고 문항을 넣습니다
          </label>
          <label className="row">
            <input type="radio" name="role" value="player" /> 응시자 — 대회에 응시합니다
          </label>
        </fieldset>

        <button type="submit">등록</button>
      </form>
    </main>
  );
}
