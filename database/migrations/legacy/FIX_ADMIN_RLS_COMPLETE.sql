-- ============================================================
-- Complete Fix for Admin RLS - Users and Verification Documents
-- ============================================================
-- This script ensures admins can view and update users and documents
-- Run this if the previous migrations didn't work
-- ============================================================

-- Step 1: Drop all existing admin policies FIRST (before dropping the function)
-- This must be done first because policies depend on the function
DROP POLICY IF EXISTS "Admins can view all users" ON public.users;
DROP POLICY IF EXISTS "Admins can update all users" ON public.users;
DROP POLICY IF EXISTS "Admins can view all verification documents" ON public.verification_documents;
DROP POLICY IF EXISTS "Admins can update all verification documents" ON public.verification_documents;

-- Step 2: Now we can drop and recreate the function
DROP FUNCTION IF EXISTS public.is_admin();

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    -- Check if the current user's own record has Admin role
    -- Users can always see their own record, so this won't cause recursion
    SELECT COALESCE(
        (SELECT user_role FROM public.users WHERE id = auth.uid()) = 'Admin'::user_role_enum,
        false
    );
$$;

-- Step 3: Set function owner to postgres (superuser)
ALTER FUNCTION public.is_admin() OWNER TO postgres;

-- Step 4: Grant execute permissions
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO service_role;

-- Step 5: Create RLS policies for users table (after function is created)
CREATE POLICY "Admins can view all users"
    ON public.users
    FOR SELECT
    USING (public.is_admin());

CREATE POLICY "Admins can update all users"
    ON public.users
    FOR UPDATE
    USING (public.is_admin());

-- Step 6: Create RLS policies for verification_documents table (after function is created)
CREATE POLICY "Admins can view all verification documents"
    ON public.verification_documents
    FOR SELECT
    USING (public.is_admin());

CREATE POLICY "Admins can update all verification documents"
    ON public.verification_documents
    FOR UPDATE
    USING (public.is_admin());

-- ============================================================
-- Step 7: Verify everything was created
-- ============================================================
SELECT 
    'Function Check' as check_type,
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM information_schema.routines 
            WHERE routine_schema = 'public' 
            AND routine_name = 'is_admin'
        ) THEN '✓ Function exists'
        ELSE '✗ Function does NOT exist'
    END as status;

SELECT 
    'Users Table Policies' as check_type,
    policyname,
    cmd as command
FROM pg_policies
WHERE tablename = 'users'
AND schemaname = 'public'
AND policyname LIKE '%Admin%'
ORDER BY policyname;

SELECT 
    'Verification Documents Policies' as check_type,
    policyname,
    cmd as command
FROM pg_policies
WHERE tablename = 'verification_documents'
AND schemaname = 'public'
AND policyname LIKE '%Admin%'
ORDER BY policyname;

-- ============================================================
-- Step 8: Test the function (uncomment to test while logged in as admin)
-- ============================================================
-- SELECT 
--     'Function Test' as test,
--     public.is_admin() as is_admin_result,
--     auth.uid() as current_user_id,
--     (SELECT user_role FROM public.users WHERE id = auth.uid()) as current_user_role;

-- ============================================================
-- Step 9: Test access (uncomment to test while logged in as admin)
-- ============================================================
-- SELECT COUNT(*) as total_users FROM public.users;
-- SELECT COUNT(*) as total_documents FROM public.verification_documents;
