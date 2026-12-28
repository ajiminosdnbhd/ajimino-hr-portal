import { NextRequest, NextResponse } from 'next/server'
import { decideRead } from '@/lib/accessRules'
import { getCaller } from '@/lib/getCaller'

// Generic server-side read route using the service-role key.
// The browser anon-key client has persistent RLS issues.
// All SELECT operations go through here to guarantee data is returned.
// That key skips the database rules, so what each role may see is decided
// here (see lib/accessRules).
//
// POST body: { table, select?, filters?, order?, limit?, countOnly? }
export async function POST(request: NextRequest) {
  const auth = await getCaller()
  if ('denied' in auth) return auth.denied
  const { caller, admin } = auth

  const body = await request.json()
  const { table, select = '*', filters = [], order, limit, countOnly } = body

  const access = decideRead(caller, { table, select, filters, order })
  if (!access.ok) return NextResponse.json({ error: 'Forbidden' }, { status: 403 })

  // Build query
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  let q: any = countOnly
    ? admin.from(table).select(access.select, { count: 'exact', head: true })
    : admin.from(table).select(access.select)

  for (const f of filters) {
    if (f.type === 'eq')  q = q.eq(f.col, f.val)
    if (f.type === 'neq') q = q.neq(f.col, f.val)
    if (f.type === 'gte') q = q.gte(f.col, f.val)
    if (f.type === 'lte') q = q.lte(f.col, f.val)
    if (f.type === 'or')  q = q.or(f.val)
    if (f.type === 'in')  q = q.in(f.col, f.val)
  }

  for (const [col, val] of access.eq) q = q.eq(col, val)
  for (const expr of access.or) q = q.or(expr)

  if (order) q = q.order(order.col, { ascending: order.asc ?? true })
  if (limit) q = q.limit(limit)

  const { data, count, error } = await q
  if (error) return NextResponse.json({ error: error.message }, { status: 500 })

  return NextResponse.json({ data: data ?? [], count: count ?? 0 })
}
