-- ============================================================
-- AJIMINO HR: stop staff changing their role, department or leave figures
-- Run in the Supabase SQL Editor, after rls_fix.sql (needs get_my_role).
--
-- Row policies cannot limit which columns change, so this uses a trigger.
-- Staff can still edit their own name and phone.
-- Not affected: HR, Management, the SQL Editor and the service-role key.
-- ============================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.protect_profile_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  -- auth.uid() is NULL for the SQL Editor and the service-role key
  IF auth.uid() IS NULL OR public.get_my_role() IN ('hr', 'management') THEN
    RETURN NEW;
  END IF;

  IF (NEW.id, NEW.role, NEW.department,
      NEW.al_entitled, NEW.ml_entitled, NEW.al_used, NEW.ml_used)
     IS DISTINCT FROM
     (OLD.id, OLD.role, OLD.department,
      OLD.al_entitled, OLD.ml_entitled, OLD.al_used, OLD.ml_used)
  THEN
    RAISE EXCEPTION 'Only HR or Management can change role, department or leave figures'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_profile_fields ON public.profiles;
CREATE TRIGGER protect_profile_fields
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_profile_fields();

COMMIT;


-- ── Check: anyone whose role does not match their department ──
-- Review these rows; the gap may already have been used.
SELECT id, name, department, role
FROM public.profiles
WHERE role <> CASE department
                WHEN 'Management' THEN 'management'
                WHEN 'HR' THEN 'hr'
                ELSE 'staff'
              END;


-- ── Check: everyone with HR or Management access ──
SELECT name, department, role
FROM public.profiles
WHERE role IN ('hr', 'management')
ORDER BY role, name;
