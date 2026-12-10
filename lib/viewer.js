// 지금 보고 있는 사람. 로그인 여부와 qz_profiles의 역할을 함께 읽는다.
//
// qz_profiles는 RLS 정책이 「본인 행만」이므로(DESIGN 3.2절) 남의 역할·이름은 읽히지 않는다.
import { createClient } from '@/lib/supabase/server';

export async function getViewer() {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) return { supabase, user: null, profile: null };

  const { data: profile } = await supabase
    .from('qz_profiles')
    .select('user_id, display_name, role')
    .eq('user_id', user.id)
    .maybeSingle();

  return { supabase, user, profile: profile ?? null };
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
