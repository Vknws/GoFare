-- ============================================================
-- Add RLS Policy for Admins to View All Verification Documents
-- ============================================================
-- This allows admins to view all verification documents
-- which is needed for the "Approve Discounted Passengers" feature
-- ============================================================
-- IMPORTANT: Uses the same is_admin() function to avoid recursion
-- ============================================================

-- Step 1: Drop existing admin policies if they exist (to avoid conflicts)
DROP POLICY IF EXISTS "Admins can view all documents" ON public.verification_documents;
DROP POLICY IF EXISTS "Admins can update all documents" ON public.verification_documents;
DROP POLICY IF EXISTS "Admins can view all verification documents" ON public.verification_documents;
DROP POLICY IF EXISTS "Admins can update all verification documents" ON public.verification_documents;

-- Step 2: Create policy for admins to view all verification documents
-- Uses the is_admin() function (should already exist from ADD_ADMIN_RLS_USERS_TABLE.sql)
CREATE POLICY "Admins can view all verification documents"
    ON public.verification_documents
    FOR SELECT
    USING (public.is_admin());

-- Step 3: Allow admins to update verification documents (for approval/rejection)
CREATE POLICY "Admins can update all verification documents"
    ON public.verification_documents
    FOR UPDATE
    USING (public.is_admin());

-- ============================================================
-- Step 4: Verify the policies were created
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
WHERE tablename = 'verification_documents'
AND schemaname = 'public'
ORDER BY policyname;

-- ============================================================
-- Step 5: Test query (uncomment to test)
-- ============================================================
-- SELECT COUNT(*) FROM public.verification_documents;
-- This should return the count if you're logged in as admin
