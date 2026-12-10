// 지금 보고 있는 사람. 로그인 여부와 qz_profiles의 역할을 함께 읽는다.
//
// qz_profiles는 RLS 정책이 「본인 행만」이므로(DESIGN 3.2절) 남의 역할·이름은 읽히지 않는다.
import { createClient, SUPABASE_ANON_KEY, SUPABASE_URL } from '@/lib/supabase/server';

// 환경 변수가 없으면 Supabase 클라이언트를 만들 수 없다.
//   그때 화면이 500으로 죽으면 공통 바닥의 build-sha·submitter 까지 사라진다(R66, R67).
//   그래서 죽는 대신 「준비되지 않음」으로 알리고 바닥은 그리게 한다.
export const SUPABASE_READY = Boolean(SUPABASE_URL && SUPABASE_ANON_KEY);

export async function getViewer() {
  if (!SUPABASE_READY) return { supabase: null, user: null, profile: null, ready: false };

  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) return { supabase, user: null, profile: null, ready: true };

  const { data: profile } = await supabase
    .from('qz_profiles')
    .select('user_id, display_name, role')
    .eq('user_id', user.id)
    .maybeSingle();

  return { supabase, user, profile: profile ?? null, ready: true };
}

// 깃허브 로그인 복귀 주소(R79)와 OAuth redirectTo에 쓸 배포 주소.
//   까닭: 로컬 주소만 넣으면 배포 앱에서만 깨진다(CLAUDE.md 3.5절 2번).
//         Vercel에서는 VERCEL_PROJECT_PRODUCTION_URL이 자동으로 들어온다.
export function siteOrigin(headerList) {
  const fromEnv = process.env.NEXT_PUBLIC_SITE_URL;
  if (fromEnv) return fromEnv.replace(/\/+$/, '');

  const production = process.env.VERCEL_PROJECT_PRODUCTION_URL;
  if (production) return `https://${production}`;

  const host = headerList?.get('x-forwarded-host') || headerList?.get('host');
  if (!host) return '';
  const proto = headerList?.get('x-forwarded-proto') || (host.startsWith('localhost') ? 'http' : 'https');
  return `${proto}://${host}`;
}
