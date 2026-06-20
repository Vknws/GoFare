-- ============================================================
-- QUICK GUIDE: Create Transport Operator and Admin Accounts
-- ============================================================
-- Copy and paste the queries below, replace the email, and run
-- ============================================================

-- ============================================================
-- STEP 1: Create Transport Operator Account
-- ============================================================
-- First, create the user in Supabase Dashboard > Authentication > Add User
-- Then run this query (replace 'operator@example.com' with actual email):

UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'operator@example.com';

-- Verify:
SELECT email, user_role, passenger_type
FROM users
WHERE email = 'operator@example.com';

-- ============================================================
-- STEP 2: Create Admin Account
-- ============================================================
-- First, create the user in Supabase Dashboard > Authentication > Add User
-- Then run this query (replace 'admin@example.com' with actual email):

UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'admin@example.com';

-- Verify:
SELECT email, user_role, passenger_type
FROM users
WHERE email = 'admin@example.com';

-- ============================================================
-- BONUS: View All Operators and Admins
-- ============================================================
SELECT 
    email,
    full_name,
    user_role,
    created_at
FROM users
WHERE user_role IN ('Transport Operator', 'Admin')
ORDER BY user_role, email;

