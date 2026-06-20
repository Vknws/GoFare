-- ============================================================
-- Final Fix for Admin RLS - No Recursion Approach
-- ============================================================
-- This approach uses the user's own record (which they can always see)
-- to determine if they're an admin, avoiding any recursion issues
-- ============================================================

-- Step 1: Clean up any existing broken policies and functions
DROP POLICY IF EXISTS "Admins can view all users" ON public.users;
DROP POLICY IF EXISTS "Admins can update all users" ON public.users;
DROP FUNCTION IF EXISTS public.is_admin();

-- Step 2: Create a function that checks the user's own record
-- This works because users can ALWAYS see their own record via "Users can view own profile" policy
-- So there's no recursion - we're just checking a record the user can already see
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    -- Query the user's own record (which they can always see)
    -- This won't cause recursion because we're using the existing policy
    SELECT COALESCE(
        (SELECT user_role FROM public.users WHERE id = auth.uid()) = 'Admin'::user_role_enum,
        false
    );
$$;

-- Step 3: Ensure function is owned by postgres
ALTER FUNCTION public.is_admin() OWNER TO postgres;

-- Step 4: Grant execute permissions
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO service_role;

-- Step 5: Create RLS policies for admins
-- These policies use the is_admin() function to check if current user is admin
CREATE POLICY "Admins can view all users"
    ON public.users
    FOR SELECT
    USING (public.is_admin());

CREATE POLICY "Admins can update all users"
    ON public.users
    FOR UPDATE
    USING (public.is_admin());

-- Step 6: Verify everything was created
SELECT 
    'Verification' as check_type,
    (SELECT COUNT(*) FROM pg_policies WHERE tablename = 'users' AND policyname = 'Admins can view all users') as view_policy_exists,
    (SELECT COUNT(*) FROM pg_policies WHERE tablename = 'users' AND policyname = 'Admins can update all users') as update_policy_exists,
    (SELECT COUNT(*) FROM information_schema.routines WHERE routine_name = 'is_admin' AND routine_schema = 'public') as function_exists;

-- Step 7: Test the function (uncomment to test)
-- SELECT public.is_admin() as is_current_user_admin;
