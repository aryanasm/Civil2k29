-- ============================================================
-- CIVIL 2K29 v9.3.8.1 — CORRECTED PROFILE + ADMIN REGISTRY
-- Correct registration table: public.class_members
-- ============================================================

-- 1) Profile fields
ALTER TABLE public.class_members
ADD COLUMN IF NOT EXISTS bio text;

ALTER TABLE public.class_members
ADD COLUMN IF NOT EXISTS avatar_url text;

-- 2) Public profile-picture bucket
INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
VALUES (
  'profile-pictures',
  'profile-pictures',
  true,
  3145728,
  ARRAY['image/jpeg','image/png','image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 3145728,
  allowed_mime_types = ARRAY['image/jpeg','image/png','image/webp'];

-- 3) Storage policies
DROP POLICY IF EXISTS "Members upload own profile picture" ON storage.objects;
DROP POLICY IF EXISTS "Members update own profile picture" ON storage.objects;
DROP POLICY IF EXISTS "Members delete own profile picture" ON storage.objects;

CREATE POLICY "Members upload own profile picture"
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

CREATE POLICY "Members update own profile picture"
ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

CREATE POLICY "Members delete own profile picture"
ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

-- 4) Secure member profile update
CREATE OR REPLACE FUNCTION public.member_update_profile(
  p_full_name text,
  p_bio text,
  p_avatar_url text
)
RETURNS public.class_members
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v public.class_members;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Login required';
  END IF;

  IF length(trim(coalesce(p_full_name,''))) < 2 THEN
    RAISE EXCEPTION 'Enter a valid name';
  END IF;

  UPDATE public.class_members
  SET
    full_name = left(trim(p_full_name), 80),
    bio = left(trim(coalesce(p_bio,'')), 180),
    avatar_url = nullif(trim(coalesce(p_avatar_url,'')), '')
  WHERE user_id = auth.uid()
    AND status = 'approved'
  RETURNING * INTO v;

  IF v.id IS NULL THEN
    RAISE EXCEPTION 'Approved member not found';
  END IF;

  RETURN v;
END;
$$;

REVOKE ALL ON FUNCTION public.member_update_profile(text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.member_update_profile(text,text,text) TO authenticated;

-- 5) Admin registration registry
-- Uses existing admin_users table directly, so it does not depend on a guessed helper function.
CREATE OR REPLACE FUNCTION public.admin_registration_registry()
RETURNS TABLE (
  id uuid,
  user_id uuid,
  full_name text,
  roll_no text,
  email text,
  status text,
  bio text,
  avatar_url text,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.admin_users a
    WHERE a.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Admin access required';
  END IF;

  RETURN QUERY
  SELECT
    m.id,
    m.user_id,
    m.full_name,
    m.roll_no,
    m.email,
    m.status,
    m.bio,
    m.avatar_url,
    m.created_at
  FROM public.class_members m
  ORDER BY m.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_registration_registry() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_registration_registry() TO authenticated;

-- 6) Refresh PostgREST schema cache
NOTIFY pgrst, 'reload schema';

-- ============================================================
-- v9.3.8.1 SETUP COMPLETE
-- ============================================================
