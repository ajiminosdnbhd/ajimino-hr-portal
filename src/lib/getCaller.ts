import { createClient, SupabaseClient } from '@supabase/supabase-js'
import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'
import { NextResponse } from 'next/server'
import type { Caller } from './accessRules'

// Server only. Identifies the signed-in user and looks up their role.
export async function getCaller(): Promise<
  { caller: Caller; admin: SupabaseClient } | { denied: NextResponse }
> {
  const cookieStore = cookies()
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    { cookies: { getAll: () => cookieStore.getAll(), setAll: () => {} } }
  )
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { denied: NextResponse.json({ error: 'Unauthorized' }, { status: 401 }) }

  const admin = createClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    { auth: { autoRefreshToken: false, persistSession: false } }
  )
  const { data: profile } = await admin
    .from('profiles')
    .select('role, department')
    .eq('id', user.id)
    .single()
  if (!profile) return { denied: NextResponse.json({ error: 'Forbidden' }, { status: 403 }) }

  return {
    caller: { id: user.id, role: profile.role, department: profile.department },
    admin,
  }
}
