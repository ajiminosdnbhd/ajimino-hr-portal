import { updateSession } from '@/lib/supabase/middleware'
import { type NextRequest } from 'next/server'

// Must live in src/ (next to app/): Next.js ignores a root middleware.ts when
// the project uses a src directory, which silently disables the login guard.
export async function middleware(request: NextRequest) {
  return await updateSession(request)
}

export const config = {
  matcher: [
    // sw.js, manifest.json and offline.html stay public so the PWA works signed out.
    '/((?!_next/static|_next/image|favicon.ico|sw\\.js$|manifest\\.json$|offline\\.html$|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)',
  ],
}
