-- ============================================================
-- Test Admin Access to Users Table
-- ============================================================
-- Run this while logged in as an admin user
-- This will help diagnose RLS issues
-- ============================================================

-- 1. Check if you can see your own user record
SELECT 
    'Own Profile Check' as test,
    id,
    email,
    user_role,
    full_name
FROM public.users
WHERE id = auth.uid();

-- 2. Test the is_admin() function
SELECT 
    'Function Test' as test,
    public.is_admin() as is_admin_result,
    auth.uid() as current_user_id;

-- 3. Try to count all users (should work if RLS policy is correct)
SELECT 
    'Count All Users' as test,
    COUNT(*) as total_users
FROM public.users;

-- 4. Try to select all users (should work if RLS policy is correct)
SELECT 
    'Select All Users' as test,
    COUNT(*) as user_count,
    COUNT(*) FILTER (WHERE user_role = 'Passenger') as passenger_count,
    COUNT(*) FILTER (WHERE passenger_type IN ('Student', 'Senior Citizen', 'Person with Disability')) as discounted_count
FROM public.users;

-- 5. Check what policies exist
SELECT 
    'RLS Policies' as test,
    policyname,
    cmd as command,
    qual as using_clause
FROM pg_policies
WHERE tablename = 'users'
AND schemaname = 'public'
ORDER BY policyname;

-- 6. Check function details
SELECT 
    'Function Details' as test,
    routine_name,
    routine_type,
    security_type
FROM information_schema.routines
WHERE routine_schema = 'public'
AND routine_name = 'is_admin';

-- 7. Check function owner (using pg_proc)
SELECT 
    'Function Owner' as test,
    p.proname as function_name,
    pg_get_userbyid(p.proowner) as function_owner,
    CASE 
        WHEN p.prosecdef THEN 'SECURITY DEFINER'
        ELSE 'SECURITY INVOKER'
    END as security_type
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname = 'public'
AND p.proname = 'is_admin';

-- 8. Test if you can access verification_documents
SELECT 
    'Verification Documents Access' as test,
    COUNT(*) as document_count
FROM public.verification_documents;

-- 9. Check verification_documents policies
SELECT 
    'Verification Documents Policies' as test,
    policyname,
    cmd as command,
    qual as using_clause
FROM pg_policies
WHERE tablename = 'verification_documents'
AND schemaname = 'public'
ORDER BY policyname;
