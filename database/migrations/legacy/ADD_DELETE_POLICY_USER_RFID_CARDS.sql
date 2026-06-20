-- ============================================================
-- Add DELETE Policy for user_rfid_cards Table
-- ============================================================
-- This allows users to delete (unlink) their own RFID cards
-- ============================================================

-- Drop existing DELETE policy if it exists (to avoid conflicts)
DROP POLICY IF EXISTS "Users can delete their own RFID cards" ON public.user_rfid_cards;

-- Policy: Users can delete their own RFID card links
-- This allows passengers to completely remove card links when unlinking
CREATE POLICY "Users can delete their own RFID cards"
    ON public.user_rfid_cards
    FOR DELETE
    USING (auth.uid() = user_id);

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

