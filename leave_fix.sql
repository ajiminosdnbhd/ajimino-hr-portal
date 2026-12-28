-- ============================================================
-- AJIMINO HR: staff reach only their own leave records
-- Run in the Supabase SQL Editor of the ajimino-hr project,
-- after rls_fix.sql (needs get_my_role).
--
-- Staff: read their own leave, apply (always pending), and ask to
--        cancel a pending or approved one. Nothing else.
-- HR/Management: unchanged.
--
-- The RESTRICTIVE policies cap the existing broader ones without
-- removing them. The service-role key and SQL Editor are unaffected.
-- ============================================================

BEGIN;

-- ── Which rows ──────────────────────────────────────────────
DROP POLICY IF EXISTS "leaves_limit_read"   ON public.leaves;
DROP POLICY IF EXISTS "leaves_limit_insert" ON public.leaves;
DROP POLICY IF EXISTS "leaves_limit_update" ON public.leaves;
DROP POLICY IF EXISTS "leaves_limit_delete" ON public.leaves;

CREATE POLICY "leaves_limit_read"
  ON public.leaves AS RESTRICTIVE FOR SELECT TO public
  USING (user_id = auth.uid() OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "leaves_limit_insert"
  ON public.leaves AS RESTRICTIVE FOR INSERT TO public
  WITH CHECK (user_id = auth.uid() OR public.get_my_role() IN ('hr', 'management'));

CREATE POLICY "leaves_limit_update"
  ON public.leaves AS RESTRICTIVE FOR UPDATE TO public
  USING (user_id = auth.uid() OR public.get_my_role() IN ('hr', 'management'))
  WITH CHECK (user_id = auth.uid() OR public.get_my_role() IN ('hr', 'management'));

-- The app never deletes leave; a staff delete would lose the record
CREATE POLICY "leaves_limit_delete"
  ON public.leaves AS RESTRICTIVE FOR DELETE TO public
  USING (public.get_my_role() IN ('hr', 'management'));


-- ── What staff may write ────────────────────────────────────
-- Without this, staff could approve their own leave.
CREATE OR REPLACE FUNCTION public.protect_leave_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR public.get_my_role() IN ('hr', 'management') THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status IS DISTINCT FROM 'pending'
       OR NEW.approved_by IS NOT NULL
       OR NEW.approved_at IS NOT NULL
    THEN
      RAISE EXCEPTION 'New leave must be pending' USING ERRCODE = '42501';
    END IF;

    -- Name and department decide who can approve, so take them from the profile
    SELECT name, department INTO NEW.user_name, NEW.department
      FROM public.profiles WHERE id = auth.uid();
    RETURN NEW;
  END IF;

  IF OLD.status NOT IN ('pending', 'approved')
     OR NEW.status IS DISTINCT FROM 'cancellation_requested'
     OR (to_jsonb(NEW) - 'status' - 'cancellation_reason')
        IS DISTINCT FROM (to_jsonb(OLD) - 'status' - 'cancellation_reason')
  THEN
    RAISE EXCEPTION 'Staff can only request cancellation of a leave'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_leave_fields ON public.leaves;
CREATE TRIGGER protect_leave_fields
  BEFORE INSERT OR UPDATE ON public.leaves
  FOR EACH ROW EXECUTE FUNCTION public.protect_leave_fields();

COMMIT;


-- ── Check: rules on leave records ───────────────────────────
SELECT policyname, permissive, cmd, roles
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'leaves'
ORDER BY permissive DESC, policyname;
