// 화면 2: 로그인. 공고 2.6.1항은 로그인 칸을 첫 화면이나 /login에 두라고 한다.
import { redirect } from 'next/navigation';
import LoginBox from '@/app/_components/LoginBox';
import { getViewer } from '@/lib/viewer';

export const dynamic = 'force-dynamic';

export default async function LoginPage({ searchParams }) {
  const sp = await searchParams;
  const { user, profile } = await getViewer();

  // 이미 로그인했으면 역할 유무에 따라 보낸다.
  if (user) redirect(profile ? '/' : '/role');

  return (
    <main>
      <h1>로그인</h1>
      <LoginBox error={sp?.e ? String(sp.e) : ''} showSignUp />
    </main>
  );
}
