-- ============================================================
-- Add RLS Policy for Operators and Admins to View All spending_history
-- ============================================================
-- This allows Transport Operators and Admins to view all transactions
-- for dashboard statistics and management purposes
-- ============================================================

-- Drop the policy if it already exists (to avoid conflicts)
DROP POLICY IF EXISTS "Operators can view all spending history" ON public.spending_history;

-- Policy: Operators and Admins can view all spending history
-- This policy allows operators and admins to see ALL transactions, not just their own
CREATE POLICY "Operators can view all spending history"
    ON public.spending_history
    FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.users
            WHERE users.id = auth.uid()
            AND (
                users.user_role = 'Transport Operator'::user_role_enum
                OR users.user_role = 'Admin'::user_role_enum
            )
        )
    );

-- Verify the policy was created
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual
FROM pg_policies 
WHERE tablename = 'spending_history'
ORDER BY policyname;

