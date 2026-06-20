-- ============================================================
-- Create Transport Operator and Admin Accounts
-- ============================================================
-- This script shows how to create operator and admin accounts
-- ============================================================

-- ============================================================
-- METHOD 1: Create accounts directly in Supabase Auth + Users table
-- ============================================================
-- Note: You need to create the auth user first, then update the users table
-- This is best done through Supabase Dashboard > Authentication > Add User
-- Then run the UPDATE queries below

-- ============================================================
-- METHOD 2: Update existing user to Transport Operator
-- ============================================================
-- If you already have a user account, you can update their role:

-- Replace 'user-email@example.com' with the actual email
-- IMPORTANT: Must also set passenger_type = NULL for non-Passenger roles
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'user-email@example.com';

-- ============================================================
-- METHOD 3: Update existing user to Admin
-- ============================================================
-- Replace 'user-email@example.com' with the actual email
-- IMPORTANT: Must also set passenger_type = NULL for non-Passenger roles
UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'user-email@example.com';

-- ============================================================
-- METHOD 4: Create via Supabase Dashboard (Recommended)
-- ============================================================
-- 1. Go to Supabase Dashboard > Authentication > Users
-- 2. Click "Add User" or "Invite User"
-- 3. Enter email and password
-- 4. After user is created, run one of the UPDATE queries above
--    to set their role to 'Transport Operator' or 'Admin'

-- ============================================================
-- Verify the user role was updated
-- ============================================================
SELECT 
    id,
    email,
    full_name,
    user_role,
    created_at
FROM users
WHERE user_role IN ('Transport Operator'::user_role_enum, 'Admin'::user_role_enum)
ORDER BY user_role, email;

-- ============================================================
-- Example: Create a test operator account
-- ============================================================
-- Step 1: Create user in Supabase Dashboard > Authentication
-- Email: operator@test.com
-- Password: (your password)
--
-- Step 2: After user is created, run this:
-- IMPORTANT: Must also set passenger_type = NULL
-- UPDATE users
-- SET 
--     user_role = 'Transport Operator',
--     passenger_type = NULL
-- WHERE email = 'operator@test.com';
--
-- Step 3: Verify:
-- SELECT email, user_role FROM users WHERE email = 'operator@test.com';

-- ============================================================
-- Example: Create a test admin account
-- ============================================================
-- Step 1: Create user in Supabase Dashboard > Authentication
-- Email: admin@test.com
-- Password: (your password)
--
-- Step 2: After user is created, run this:
-- IMPORTANT: Must also set passenger_type = NULL
-- UPDATE users
-- SET 
--     user_role = 'Admin',
--     passenger_type = NULL
-- WHERE email = 'admin@test.com';
--
-- Step 3: Verify:
-- SELECT email, user_role FROM users WHERE email = 'admin@test.com';

