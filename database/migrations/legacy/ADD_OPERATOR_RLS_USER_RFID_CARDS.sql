-- ============================================================
-- Add RLS Policy for Operators and Admins to View All user_rfid_cards
-- ============================================================
-- This allows Transport Operators and Admins to view all card holders
-- for dashboard statistics and management purposes
-- ============================================================

-- Drop the policy if it already exists (to avoid conflicts)
DROP POLICY IF EXISTS "Operators and Admins can view all RFID cards" ON user_rfid_cards;

-- Policy: Operators and Admins can view all RFID cards
-- This policy allows operators and admins to see ALL cards, not just their own
CREATE POLICY "Operators and Admins can view all RFID cards"
    ON user_rfid_cards FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM users 
            WHERE id = auth.uid() 
            AND (
                user_role = 'Transport Operator'::user_role_enum
                OR user_role = 'Admin'::user_role_enum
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
WHERE tablename = 'user_rfid_cards'
ORDER BY policyname;

