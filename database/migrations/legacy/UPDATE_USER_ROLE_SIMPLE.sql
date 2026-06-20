-- ============================================================
-- Simple SQL to Update User Role
-- ============================================================
-- Use this if the :: syntax doesn't work
-- ============================================================

-- ============================================================
-- IMPORTANT: When changing role to Transport Operator or Admin,
-- you MUST also set passenger_type = NULL due to check constraint
-- ============================================================

-- Update to Transport Operator
-- Replace 'your-email@example.com' with the actual email
UPDATE users
SET 
    user_role = 'Transport Operator',
    passenger_type = NULL
WHERE email = 'your-email@example.com';

-- ============================================================
-- Update to Admin
-- ============================================================
UPDATE users
SET 
    user_role = 'Admin',
    passenger_type = NULL
WHERE email = 'your-email@example.com';

-- ============================================================
-- Verify the update
-- ============================================================
SELECT email, user_role, full_name
FROM users
WHERE email = 'your-email@example.com';

