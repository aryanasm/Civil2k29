-- CIVIL 2K29 v9.3.12 — DATABASE PERSISTENCE FIX
-- This makes profile name, bio and avatar_url persist in public.class_members.

ALTER TABLE public.class_members
  ADD COLUMN IF NOT EXISTS bio text,
  ADD COLUMN IF NOT EXISTS avatar_url text;

CREATE OR REPLACE FUNCTION public.member_update_profile(
  p_full_name text,
  p_bio text,
  p_avatar_url text
)
RETURNS SETOF public.class_members
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.class_members
  SET
    full_name = NULLIF(BTRIM(p_full_name), ''),
    bio = NULLIF(BTRIM(COALESCE(p_bio, '')), ''),
    avatar_url = NULLIF(BTRIM(COALESCE(p_avatar_url, '')), '')
  WHERE user_id = auth.uid();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member profile not found';
  END IF;

  RETURN QUERY
  SELECT *
  FROM public.class_members
  WHERE user_id = auth.uid()
  LIMIT 1;
END;
$$;

REVOKE ALL ON FUNCTION public.member_update_profile(text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.member_update_profile(text,text,text) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- Verify current saved values after using the app:
SELECT user_id, roll_no, full_name, bio, avatar_url
FROM public.class_members
ORDER BY created_at DESC;
