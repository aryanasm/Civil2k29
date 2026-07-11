-- ============================================================
-- CIVIL 2K29 v9.3.9 — STRICT PROFILE PHOTO SECURITY
-- Run AFTER v9.3.8.1 SQL.
-- Frontend upload path: auth.uid()/avatar.ext
-- ============================================================

DROP POLICY IF EXISTS "Authenticated users upload profile pictures" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users update profile pictures" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users delete profile pictures" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users read profile pictures" ON storage.objects;

DROP POLICY IF EXISTS "Members upload own profile picture" ON storage.objects;
DROP POLICY IF EXISTS "Members update own profile picture" ON storage.objects;
DROP POLICY IF EXISTS "Members delete own profile picture" ON storage.objects;
DROP POLICY IF EXISTS "Members read profile pictures" ON storage.objects;

-- Public bucket images may be read, but this policy also supports authenticated upsert.
CREATE POLICY "Members read profile pictures"
ON storage.objects
FOR SELECT
TO authenticated
USING (bucket_id = 'profile-pictures');

-- A logged-in user may create files only inside their own UID folder.
CREATE POLICY "Members upload own profile picture"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

-- Required for upsert; both the old and new object must remain in the user's UID folder.
CREATE POLICY "Members update own profile picture"
ON storage.objects
FOR UPDATE
TO authenticated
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
FOR DELETE
TO authenticated
USING (
  bucket_id = 'profile-pictures'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

-- Keep profile fields writable only through the secure RPC already installed.
REVOKE ALL ON FUNCTION public.member_update_profile(text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.member_update_profile(text,text,text) TO authenticated;

-- Keep the full registration registry admin-only.
REVOKE ALL ON FUNCTION public.admin_registration_registry() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_registration_registry() TO authenticated;

-- Optional verification: should show four profile-picture policies.
SELECT policyname, cmd, roles
FROM pg_policies
WHERE schemaname = 'storage'
  AND tablename = 'objects'
  AND policyname LIKE 'Members % profile picture'
ORDER BY policyname;

-- ============================================================
-- v9.3.9 SECURITY UPDATE COMPLETE
-- ============================================================
