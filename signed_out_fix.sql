-- ============================================================
-- AJIMINO HR: nothing is readable or writable without signing in
-- Run in the Supabase SQL Editor of the ajimino-hr project.
--
-- Adds one RESTRICTIVE policy per table for the anon role. It caps
-- the older "public" policies without removing them, and does not
-- affect signed-in users or the service-role key.
--
-- Undo for a table:  DROP POLICY "block_signed_out" ON public.<table>;
-- ============================================================

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'announcements', 'bookings', 'events', 'leaves',
    'payslips', 'policies', 'profiles', 'staff'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS "block_signed_out" ON public.%I', t);
    EXECUTE format(
      'CREATE POLICY "block_signed_out" ON public.%I AS RESTRICTIVE FOR ALL TO anon USING (false) WITH CHECK (false)', t);
  END LOOP;
END;
$$;


-- ── Check: tables with the block in place ───────────────────
SELECT tablename, permissive, cmd, roles
FROM pg_policies
WHERE schemaname = 'public' AND policyname = 'block_signed_out'
ORDER BY tablename;
