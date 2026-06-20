-- ============================================================
-- Diagnostic Queries for Card Holder Count Issue
-- ============================================================
-- Run these queries to diagnose why only 1 card is showing
-- ============================================================

-- 1. Check how many active cards exist in user_rfid_cards
SELECT 
    COUNT(*) as total_active_cards,
    COUNT(DISTINCT card_id) as unique_active_cards
FROM user_rfid_cards
WHERE is_active = true;

-- 2. List all active cards with their user IDs
SELECT 
    card_id,
    user_id,
    is_active,
    linked_at
FROM user_rfid_cards
WHERE is_active = true
ORDER BY card_id;

-- 3. Check the current logged-in user's role
-- (Run this while logged in as the operator)
SELECT 
    id,
    email,
    user_role,
    full_name
FROM users
WHERE id = auth.uid();

-- 4. Check if the RLS policy exists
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

-- 5. Check all users with Transport Operator role
SELECT 
    id,
    email,
    user_role,
    full_name
FROM users
WHERE user_role = 'Transport Operator'::user_role_enum;

-- 6. Test if the RLS policy would allow access
-- (This simulates what the policy checks)
SELECT 
    EXISTS (
        SELECT 1 FROM users 
        WHERE id = auth.uid() 
        AND (
            user_role = 'Transport Operator'::user_role_enum
            OR user_role = 'Admin'::user_role_enum
        )
    ) as operator_has_access;

