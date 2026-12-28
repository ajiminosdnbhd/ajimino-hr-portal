// Who may read, upload and delete what. Used by the server routes, which run
// with the service-role key and therefore skip the database's own rules.

export type Role = 'management' | 'hr' | 'staff'

export interface Caller {
  id: string
  role: Role
  department: string
}

export type Filter =
  | { type: 'eq' | 'neq' | 'gte' | 'lte'; col: string; val: string | number }
  | { type: 'or'; val: string }
  | { type: 'in'; col: string; val: (string | number)[] }

export interface ReadRequest {
  table: string
  select: string
  filters: Filter[]
  order?: { col: string; asc?: boolean }
}

export type ReadDecision =
  | { ok: false }
  | {
      ok: true
      select: string
      // Added to the query on top of the caller's own filters (all are ANDed)
      eq: [string, string][]
      or: string[]
    }

const TABLES = ['profiles', 'leaves', 'bookings', 'events', 'announcements', 'policies', 'payslips']

// What staff may see about their colleagues
const DIRECTORY_COLUMNS = ['id', 'name', 'department', 'role']

const COLUMN = /^[a-z_]+$/
// Plain column names only: no embedded tables such as "*, payslips(*)"
const SELECT = /^(\*|[a-z_]+(\s*,\s*[a-z_]+)*)$/

export function isHrOrManagement(caller: Caller) {
  return caller.role === 'hr' || caller.role === 'management'
}

export function decideRead(caller: Caller, req: ReadRequest): ReadDecision {
  const { table, select, filters, order } = req

  if (!TABLES.includes(table)) return { ok: false }
  if (typeof select !== 'string' || !SELECT.test(select)) return { ok: false }
  if (!Array.isArray(filters)) return { ok: false }
  if (filters.some(f => f.type !== 'or' && !COLUMN.test(f.col))) return { ok: false }
  if (order && !COLUMN.test(order.col)) return { ok: false }

  const allow = { ok: true as const, select, eq: [] as [string, string][], or: [] as string[] }
  if (isHrOrManagement(caller)) return allow

  switch (table) {
    case 'payslips':
    case 'leaves':
      allow.eq.push(['user_id', caller.id])
      return allow

    case 'announcements':
      allow.or.push(
        'visibility.eq.all,' +
        `and(visibility.eq.department,target_departments.cs.{${caller.department}}),` +
        `and(visibility.eq.individual,target_user_ids.cs.{${caller.id}})`
      )
      return allow

    case 'policies':
      allow.or.push(`target_departments.eq.{},target_departments.ov.{All,${caller.department}}`)
      return allow

    case 'profiles': {
      const ownRow = filters.some(f => f.type === 'eq' && f.col === 'id' && f.val === caller.id)
      if (ownRow) return allow

      // Colleagues: directory columns only, including in filters and ordering,
      // so hidden values cannot be inferred from which rows come back
      const safe = (col: string) => DIRECTORY_COLUMNS.includes(col)
      if (filters.some(f => f.type === 'or' || !safe(f.col))) return { ok: false }
      if (order && !safe(order.col)) return { ok: false }
      if (select === '*') return { ...allow, select: DIRECTORY_COLUMNS.join(', ') }
      return select.split(',').every(c => safe(c.trim())) ? allow : { ok: false }
    }

    // Bookings and events are shared: clash detection needs all of them
    default:
      return allow
  }
}

// Files are stored as <uploader or staff id>/<file name>
function splitPath(path: string): [string, string] | null {
  const parts = path.split('/')
  if (parts.length !== 2) return null
  const [folder, name] = parts
  if (!folder || !name || name === '.' || name === '..' || name.includes('\\')) return null
  if (!/^[0-9a-f-]{36}$/i.test(folder)) return null
  return [folder, name]
}

export function canUpload(caller: Caller, bucket: string, path: string) {
  const parts = splitPath(path)
  if (!parts) return false
  const [folder] = parts

  switch (bucket) {
    case 'payslips':
      return isHrOrManagement(caller)
    case 'announcements':
    case 'policy-attachments':
      return isHrOrManagement(caller) && folder === caller.id
    case 'receipts':
      return folder === caller.id || isHrOrManagement(caller)
    default:
      return false
  }
}

export function canDelete(caller: Caller) {
  return isHrOrManagement(caller)
}
