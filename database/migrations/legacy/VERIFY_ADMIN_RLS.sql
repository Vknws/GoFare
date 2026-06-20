-- ============================================================
-- Verify Admin RLS Setup
-- ============================================================
-- Run this after running ADD_ADMIN_RLS_USERS_TABLE.sql
-- to verify everything is set up correctly
-- ============================================================

-- 1. Check if the function exists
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

-- 2. Check function details
SELECT 
    'Function Details' as check_type,
    routine_name,
    routine_type,
    security_type,
    data_type as return_type
FROM information_schema.routines
WHERE routine_schema = 'public'
AND routine_name = 'is_admin';

-- 3. Check if policies exist
SELECT 
    'Policy Check' as check_type,
    policyname,
    cmd as command,
    CASE 
        WHEN policyname IS NOT NULL THEN '✓ Policy exists'
        ELSE '✗ Policy does NOT exist'
    END as status
FROM pg_policies
WHERE tablename = 'users'
AND schemaname = 'public'
AND policyname IN ('Admins can view all users', 'Admins can update all users')
ORDER BY policyname;

-- 4. Test the function (run this while logged in as admin)
-- This should return true if you're an admin
SELECT 
    'Function Test' as check_type,
    public.is_admin() as is_current_user_admin,
    auth.uid() as current_user_id;

-- 5. Check your current user role
SELECT 
    'Current User Check' as check_type,
    id,
    email,
    user_role,
    full_name
FROM public.users
WHERE id = auth.uid();

-- 6. Try to count all users (should work if you're admin)
SELECT 
    'Access Test' as check_type,
    COUNT(*) as total_users,
    COUNT(*) FILTER (WHERE user_role = 'Passenger') as total_passengers,
    COUNT(*) FILTER (WHERE passenger_type IN ('Student', 'Senior Citizen', 'Person with Disability')) as discounted_passengers
FROM public.users;
