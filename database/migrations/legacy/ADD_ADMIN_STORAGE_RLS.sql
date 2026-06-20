-- ============================================================
-- Add Storage Bucket RLS Policy for Admins
-- ============================================================
-- This allows admins to view/download all documents from the
-- verification-documents storage bucket
-- ============================================================
-- IMPORTANT: This must be set up in Supabase Dashboard > Storage > Policies
-- ============================================================
-- 
-- Instructions:
-- 1. Go to Supabase Dashboard
-- 2. Click on Storage in the left sidebar
-- 3. Click on the "verification-documents" bucket
-- 4. Click on the "Policies" tab
-- 5. Click "New Policy"
-- 6. Select "For full customization" or use the SQL editor
-- 7. Copy and paste the policy SQL below
-- ============================================================

-- Policy for Admins to View/Download All Documents
-- Policy Name: "Admins can view all documents"
-- Allowed Operation: SELECT
-- Policy Definition:
/*
(bucket_id = 'verification-documents'::text) AND 
EXISTS (
    SELECT 1 FROM public.users 
    WHERE id = auth.uid() 
    AND user_role = 'Admin'::user_role_enum
)
*/

-- Alternative: Use the is_admin() function (if it exists)
-- Policy Definition:
/*
(bucket_id = 'verification-documents'::text) AND 
public.is_admin()
*/

-- ============================================================
-- Note: Storage bucket policies are managed through the Supabase Dashboard
-- The SQL above is for reference - you need to create it in the Dashboard
-- ============================================================

-- To verify the policy exists, check in Supabase Dashboard > Storage > verification-documents > Policies
