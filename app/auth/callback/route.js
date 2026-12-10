// 깃허브 로그인 복귀 지점(R79). 깃허브 인증 뒤 Supabase가 code를 들고 여기로 돌아온다.
//   라우트 핸들러에서는 쿠키를 쓸 수 있으므로 세션을 여기서 심는다.
import { NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';

export async function GET(request) {
  const url = new URL(request.url);
  const code = url.searchParams.get('code');
  const oauthError = url.searchParams.get('error_description') || url.searchParams.get('error');

  if (oauthError) {
    return NextResponse.redirect(
      new URL(`/login?e=${encodeURIComponent(`깃허브 로그인이 끝나지 않았습니다: ${oauthError}`)}`, request.url),
    );
  }
  if (!code) {
    return NextResponse.redirect(
      new URL(`/login?e=${encodeURIComponent('깃허브에서 인증 코드를 받지 못했습니다')}`, request.url),
    );
  }

  const supabase = await createClient();
  const { error } = await supabase.auth.exchangeCodeForSession(code);

  if (error) {
    return NextResponse.redirect(
      new URL(`/login?e=${encodeURIComponent(`로그인을 마치지 못했습니다: ${error.message}`)}`, request.url),
    );
  }

  // 첫 로그인이면 qz_profiles 행이 없다 → 역할 선택 화면으로 보낸다.
  const {
    data: { user },
  } = await supabase.auth.getUser();

  let next = '/login';
  if (user) {
    const { data: profile } = await supabase
      .from('qz_profiles')
      .select('user_id')
      .eq('user_id', user.id)
      .maybeSingle();
    next = profile ? '/' : '/role';
  }

  return NextResponse.redirect(new URL(next, request.url));
}
