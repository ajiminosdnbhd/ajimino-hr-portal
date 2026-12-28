-- ============================================================
-- AJIMINO HR: restrict payslip and receipt files
-- Run in the Supabase SQL Editor, after rls_fix.sql.
--
-- Files are stored as <staff user id>/<file name>.
--   payslips: staff read their own; HR/Management read and manage all
--   receipts: staff read and upload their own; HR/Management all
--
-- The RESTRICTIVE policies cap access even if another, broader
-- policy exists on storage.objects (e.g. one added in the dashboard).
-- They do not apply to the service-role key.
-- ============================================================

BEGIN;

-- Public buckets serve files by URL without checking any policy
UPDATE storage.buckets SET public = false WHERE id IN ('payslips', 'receipts');

DROP POLICY IF EXISTS "auth_read_payslips" ON storage.objects;
DROP POLICY IF EXISTS "auth_read_receipts" ON storage.objects;


-- ── Payslips ────────────────────────────────────────────────
DROP POLICY IF EXISTS "payslips_read"         ON storage.objects;
DROP POLICY IF EXISTS "payslips_hr_insert"    ON storage.objects;
DROP POLICY IF EXISTS "payslips_hr_update"    ON storage.objects;
DROP POLICY IF EXISTS "payslips_hr_delete"    ON storage.objects;
DROP POLICY IF EXISTS "payslips_limit_read"   ON storage.objects;
DROP POLICY IF EXISTS "payslips_limit_insert" ON storage.objects;
DROP POLICY IF EXISTS "payslips_limit_update" ON storage.objects;
DROP POLICY IF EXISTS "payslips_limit_delete" ON storage.objects;

CREATE POLICY "payslips_read"
  ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'payslips' AND (
    (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management')));

CREATE POLICY "payslips_hr_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'payslips' AND public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_hr_update"
  ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'payslips' AND public.get_my_role() IN ('hr', 'management'))
  WITH CHECK (bucket_id = 'payslips' AND public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_hr_delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'payslips' AND public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_limit_read"
  ON storage.objects AS RESTRICTIVE FOR SELECT TO public
  USING (bucket_id <> 'payslips'
    OR (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_limit_insert"
  ON storage.objects AS RESTRICTIVE FOR INSERT TO public
  WITH CHECK (bucket_id <> 'payslips' OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_limit_update"
  ON storage.objects AS RESTRICTIVE FOR UPDATE TO public
  USING (bucket_id <> 'payslips' OR public.get_my_role() IN ('hr', 'management'))
  WITH CHECK (bucket_id <> 'payslips' OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "payslips_limit_delete"
  ON storage.objects AS RESTRICTIVE FOR DELETE TO public
  USING (bucket_id <> 'payslips' OR public.get_my_role() IN ('hr', 'management'));


-- ── MC receipts ─────────────────────────────────────────────
DROP POLICY IF EXISTS "receipts_read"         ON storage.objects;
DROP POLICY IF EXISTS "receipts_insert"       ON storage.objects;
DROP POLICY IF EXISTS "receipts_limit_read"   ON storage.objects;
DROP POLICY IF EXISTS "receipts_limit_insert" ON storage.objects;
DROP POLICY IF EXISTS "receipts_limit_update" ON storage.objects;
DROP POLICY IF EXISTS "receipts_limit_delete" ON storage.objects;

CREATE POLICY "receipts_read"
  ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'receipts' AND (
    (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management')));

CREATE POLICY "receipts_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'receipts' AND (
    (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management')));

CREATE POLICY "receipts_limit_read"
  ON storage.objects AS RESTRICTIVE FOR SELECT TO public
  USING (bucket_id <> 'receipts'
    OR (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "receipts_limit_insert"
  ON storage.objects AS RESTRICTIVE FOR INSERT TO public
  WITH CHECK (bucket_id <> 'receipts'
    OR (storage.foldername(name))[1] = auth.uid()::text
    OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "receipts_limit_update"
  ON storage.objects AS RESTRICTIVE FOR UPDATE TO public
  USING (bucket_id <> 'receipts' OR public.get_my_role() IN ('hr', 'management'))
  WITH CHECK (bucket_id <> 'receipts' OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "receipts_limit_delete"
  ON storage.objects AS RESTRICTIVE FOR DELETE TO public
  USING (bucket_id <> 'receipts' OR public.get_my_role() IN ('hr', 'management'));

COMMIT;


-- ── Check: list every policy on stored files ────────────────
SELECT policyname, permissive, cmd, roles, qual, with_check
FROM pg_policies
WHERE schemaname = 'storage' AND tablename = 'objects'
ORDER BY policyname;
