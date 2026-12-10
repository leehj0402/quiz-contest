// 서버(서버 컴포넌트·서버 액션·라우트 핸들러)에서 쓰는 Supabase 클라이언트.
//
// publishable(anon) 키만 쓴다. secret 키(옛 service_role)는 쓰지 않는다.
//   까닭: secret 키는 RLS를 모두 무시한다. 한 번이라도 쓰면 그 경로가 허점이 되고,
//         실수로 브라우저로 내려가면 저장소 전체가 열린다(CLAUDE.md 2절, DESIGN 3.5절).
import { createServerClient } from '@supabase/ssr';
import { cookies } from 'next/headers';

export const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;
export const SUPABASE_ANON_KEY = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;

export async function createClient() {
  const cookieStore = await cookies();

  return createServerClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    cookies: {
      getAll() {
        return cookieStore.getAll();
      },
      setAll(list) {
        try {
          for (const { name, value, options } of list) {
            cookieStore.set(name, value, options);
          }
        } catch {
          // 서버 컴포넌트에서는 쿠키를 쓸 수 없다. 세션 갱신은 middleware.js가 한다.
        }
      },
    },
  });
}
