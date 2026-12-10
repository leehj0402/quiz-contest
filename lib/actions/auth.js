'use server';

// 로그인·로그아웃·역할 등록. 모두 서버에서 한다.
//   까닭: 브라우저에 비밀 값과 권한 검사를 두지 않는다(S1, R47).
import { headers } from 'next/headers';
import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';
import { siteOrigin } from '@/lib/viewer';

// 로그인 뒤 갈 곳: qz_profiles 행이 없으면 역할 선택 화면으로 보낸다.
async function afterLogin(supabase) {
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return '/login';

  const { data: profile } = await supabase
    .from('qz_profiles')
    .select('user_id')
    .eq('user_id', user.id)
    .maybeSingle();

  return profile ? '/' : '/role';
}

export async function signIn(formData) {
  const email = String(formData.get('email') ?? '').trim();
  const password = String(formData.get('password') ?? '');

  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });

  if (error) {
    redirect(`/login?e=${encodeURIComponent(`로그인하지 못했습니다: ${error.message}`)}`);
  }

  const next = await afterLogin(supabase);
  revalidatePath('/', 'layout');
  redirect(next);
}

// 가입. 채점용 계정을 만들 때 쓴다(공고 4.2절 1번).
// 채점 표지를 붙이지 않는다 — 공고 2.6절 목록에 없는 요소다.
export async function signUp(formData) {
  const email = String(formData.get('email') ?? '').trim();
  const password = String(formData.get('password') ?? '');

  const supabase = await createClient();
  const { error } = await supabase.auth.signUp({ email, password });

  if (error) {
    redirect(`/login?e=${encodeURIComponent(`가입하지 못했습니다: ${error.message}`)}`);
  }

  const next = await afterLogin(supabase);
  revalidatePath('/', 'layout');
  redirect(next);
}

// 깃허브 로그인(R73, R79).
//   복귀 주소를 **배포 주소**로 만든다. 로컬 주소만 넣으면 배포 앱에서만 깨진다.
export async function signInWithGithub() {
  const supabase = await createClient();
  const headerList = await headers();
  const origin = siteOrigin(headerList);

  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: 'github',
    options: { redirectTo: `${origin}/auth/callback` },
  });

  if (error || !data?.url) {
    redirect(
      `/login?e=${encodeURIComponent(
        `깃허브 로그인을 시작하지 못했습니다: ${error?.message ?? '주소를 받지 못했습니다'}`,
      )}`,
    );
  }

  redirect(data.url);
}

export async function signOut() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  revalidatePath('/', 'layout');
  redirect('/');
}

// 역할과 표시 이름 등록(R4, R5). 쓰기는 Postgres 함수로만 한다.
export async function register(formData) {
  const displayName = String(formData.get('display_name') ?? '').trim();
  const role = String(formData.get('role') ?? '');

  const supabase = await createClient();
  const { data, error } = await supabase.rpc('qz_register', {
    p_display_name: displayName,
    p_role: role,
  });

  if (error) {
    redirect(`/role?r=${encodeURIComponent(`막힘: ${error.message}`)}`);
  }
  if (!data?.ok) {
    redirect(`/role?r=${encodeURIComponent(data?.result ?? '막힘: 등록하지 못했습니다')}`);
  }

  revalidatePath('/', 'layout');
  redirect('/');
}
