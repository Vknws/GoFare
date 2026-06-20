-- ============================================================
-- Simple Fix for Admin RLS - Alternative Approach
-- ============================================================
-- If the SECURITY DEFINER function approach doesn't work,
-- this uses a simpler policy that checks the user's own record
-- ============================================================

-- Step 1: Drop the existing broken policies
DROP POLICY IF EXISTS "Admins can view all users" ON public.users;
DROP POLICY IF EXISTS "Admins can update all users" ON public.users;

-- Step 2: Drop the function if it exists (we'll recreate it)
DROP FUNCTION IF EXISTS public.is_admin();

-- Step 3: Create a simpler function using SQL language
-- This checks the user's own record which they can always see
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    -- Check if the current user's own record has Admin role
    -- Since users can see their own record (via "Users can view own profile" policy),
    -- this query won't cause recursion
    SELECT COALESCE(
        (SELECT user_role FROM public.users WHERE id = auth.uid()) = 'Admin'::user_role_enum,
        false
    );
$$;

-- Step 4: Set function owner to postgres
ALTER FUNCTION public.is_admin() OWNER TO postgres;

-- Step 5: Grant execute permissions
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO service_role;

-- Step 6: Create the RLS policies
CREATE POLICY "Admins can view all users"
    ON public.users
    FOR SELECT
    USING (public.is_admin() = true);

CREATE POLICY "Admins can update all users"
    ON public.users
    FOR UPDATE
    USING (public.is_admin() = true);

-- Step 7: Verify
SELECT 
    'Setup Complete' as status,
    COUNT(*) as policy_count
FROM pg_policies
WHERE tablename = 'users'
AND schemaname = 'public'
AND policyname IN ('Admins can view all users', 'Admins can update all users');
