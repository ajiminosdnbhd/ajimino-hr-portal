import { NextRequest, NextResponse } from 'next/server'
import { canDelete, canUpload } from '@/lib/accessRules'
import { getCaller } from '@/lib/getCaller'

// Server-side storage operations using the service-role key.
// That key skips the storage rules, so each request is checked here against
// the caller's role and the file path (see lib/accessRules).

const ALLOWED_BUCKETS = ['announcements', 'policy-attachments', 'receipts', 'payslips']
const MAX_FILE_SIZE = 20 * 1024 * 1024 // 20 MB
const ALLOWED_MIME_TYPES = [
  'application/pdf',
  'image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic',
]

// POST multipart/form-data: { file: File, bucket: string, path: string }
export async function POST(request: NextRequest) {
  const auth = await getCaller()
  if ('denied' in auth) return auth.denied
  const { caller, admin } = auth

  const formData = await request.formData()
  const file = formData.get('file') as File | null
  const bucket = formData.get('bucket') as string | null
  const path = formData.get('path') as string | null

  if (!file || !bucket || !path) {
    return NextResponse.json({ error: 'Missing file, bucket, or path' }, { status: 400 })
  }

  // Validate bucket is one of the known buckets (prevent arbitrary bucket access)
  if (!ALLOWED_BUCKETS.includes(bucket)) {
    return NextResponse.json({ error: 'Invalid bucket' }, { status: 400 })
  }

  if (!canUpload(caller, bucket, path)) {
    return NextResponse.json({ error: 'Forbidden' }, { status: 403 })
  }

  // Validate file size
  if (file.size > MAX_FILE_SIZE) {
    return NextResponse.json({ error: 'File too large. Maximum size is 20 MB.' }, { status: 400 })
  }

  // Validate MIME type
  if (!ALLOWED_MIME_TYPES.includes(file.type)) {
    return NextResponse.json({ error: 'File type not allowed. Please upload a PDF or image.' }, { status: 400 })
  }

  const arrayBuffer = await file.arrayBuffer()
  const buffer = Buffer.from(arrayBuffer)

  const { error } = await admin.storage
    .from(bucket)
    .upload(path, buffer, {
      contentType: file.type,
      upsert: false,
    })

  if (error) {
    // If file already exists, return a clear message instead of a generic one
    if (error.message.includes('already exists') || error.message.includes('duplicate')) {
      return NextResponse.json({ error: 'A file with this name already exists.' }, { status: 409 })
    }
    return NextResponse.json({ error: error.message }, { status: 500 })
  }

  return NextResponse.json({ path })
}

// DELETE JSON body: { bucket: string, path: string }
export async function DELETE(request: NextRequest) {
  const auth = await getCaller()
  if ('denied' in auth) return auth.denied
  const { caller, admin } = auth

  const body = await request.json().catch(() => null)
  const bucket = body?.bucket as string | null
  const path = body?.path as string | null

  if (!bucket || !path) {
    return NextResponse.json({ error: 'Missing bucket or path' }, { status: 400 })
  }

  if (!ALLOWED_BUCKETS.includes(bucket)) {
    return NextResponse.json({ error: 'Invalid bucket' }, { status: 400 })
  }

  if (!canDelete(caller)) {
    return NextResponse.json({ error: 'Forbidden' }, { status: 403 })
  }

  const { error } = await admin.storage.from(bucket).remove([path])

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 })
  }

  return NextResponse.json({ success: true })
}
