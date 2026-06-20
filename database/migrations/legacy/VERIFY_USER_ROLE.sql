-- ============================================================
-- Verify User Role Update
-- ============================================================
-- Replace 'your-email@example.com' with the actual email
-- ============================================================

-- Simple verification query (works with or without limit)
SELECT 
    email, 
    user_role, 
    passenger_type,
    full_name
FROM users 
WHERE email = 'your-email@example.com';

-- ============================================================
-- Alternative: List all operators and admins
-- ============================================================
SELECT 
    email, 
    user_role, 
    passenger_type,
    full_name,
    created_at
FROM users 
WHERE user_role IN ('Transport Operator', 'Admin')
ORDER BY user_role, email;

-- ============================================================
-- Check specific user by email (use this one)
-- ============================================================
-- Replace 'operator@test.com' with your actual email
SELECT email, user_role, passenger_type, full_name
FROM users 
WHERE email = 'operator@test.com';

