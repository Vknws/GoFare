-- ============================================================
-- Add RLS Policy for Admins to View All Users
-- ============================================================
-- This allows admins to view all users in the users table
-- which is needed for the "Approve Discounted Passengers" feature
-- ============================================================
-- IMPORTANT: Uses SECURITY DEFINER function to avoid infinite recursion
-- ============================================================

-- Step 1: Create a function to check if current user is admin
-- This function uses SECURITY DEFINER to bypass RLS and avoid recursion
-- IMPORTANT: The function must be owned by a superuser to bypass RLS
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
STABLE
AS $$
DECLARE
    user_role_value user_role_enum;
BEGIN
    -- Query the users table - SECURITY DEFINER runs as function owner (postgres)
    -- This should bypass RLS, but we need to ensure the function owner has rights
    SELECT user_role INTO user_role_value
    FROM public.users
    WHERE id = auth.uid();
    
    -- Return true if user_role is 'Admin'
    RETURN COALESCE(user_role_value = 'Admin'::user_role_enum, false);
EXCEPTION
    WHEN OTHERS THEN
        -- If there's any error (user doesn't exist, etc.), return false
        RETURN false;
END;
$$;

-- Ensure the function is owned by postgres (superuser) to bypass RLS
ALTER FUNCTION public.is_admin() OWNER TO postgres;

-- Step 2: Drop existing policies if they exist (to avoid conflicts)
DROP POLICY IF EXISTS "Admins can view all users" ON public.users;
DROP POLICY IF EXISTS "Admins can update all users" ON public.users;

-- Step 3: Create policy for admins to view all users
-- Uses the SECURITY DEFINER function to avoid recursion
CREATE POLICY "Admins can view all users"
    ON public.users
    FOR SELECT
    USING (public.is_admin());

-- Step 4: Allow admins to update users (for discount_verification_status)
CREATE POLICY "Admins can update all users"
    ON public.users
    FOR UPDATE
    USING (public.is_admin());

-- ============================================================
-- Step 5: Ensure function owner is postgres (superuser)
-- This is critical for SECURITY DEFINER to bypass RLS
-- ============================================================
ALTER FUNCTION public.is_admin() OWNER TO postgres;

-- ============================================================
-- Step 6: Grant execute permission on the function
-- ============================================================
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO service_role;

-- ============================================================
-- Step 6: Verify the function works
-- ============================================================
-- Test the function (should return true if you're logged in as admin)
-- SELECT public.is_admin() as is_current_user_admin;

-- ============================================================
-- Step 7: Verify the policies were created
-- ============================================================
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual
FROM pg_policies
WHERE tablename = 'users'
AND schemaname = 'public'
ORDER BY policyname;

-- ============================================================
-- Step 8: Verify the function exists
-- ============================================================
SELECT 
    routine_name,
    routine_type,
    security_type
FROM information_schema.routines
WHERE routine_schema = 'public'
AND routine_name = 'is_admin';
