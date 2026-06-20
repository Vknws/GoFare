-- DEBUG: Check if database is set up correctly
-- Run these queries in Supabase SQL Editor to diagnose the issue

-- ==============================================
-- CHECK 1: Do the enum types exist?
-- ==============================================
SELECT 'Checking enums...' as status;

SELECT enum_range(NULL::user_role_enum) as user_roles;
SELECT enum_range(NULL::passenger_type_enum) as passenger_types;
SELECT enum_range(NULL::verification_status_enum) as verification_statuses;

-- If you get "type does not exist" errors above, the migration didn't run!

-- ==============================================
-- CHECK 2: Does the users table exist?
-- ==============================================
SELECT 'Checking tables...' as status;

SELECT table_name, table_type 
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('users', 'verification_documents');

-- Should show: users and verification_documents

-- ==============================================
-- CHECK 3: What columns exist in users table?
-- ==============================================
SELECT 'Checking users table columns...' as status;

SELECT column_name, data_type, is_nullable
FROM information_schema.columns 
WHERE table_name = 'users' 
AND table_schema = 'public'
ORDER BY ordinal_position;

-- Should show: id, email, phone_number, full_name, user_role, passenger_type, etc.

-- ==============================================
-- CHECK 4: Does the trigger exist?
-- ==============================================
SELECT 'Checking triggers...' as status;

SELECT trigger_name, event_manipulation, event_object_table
FROM information_schema.triggers
WHERE trigger_schema = 'public'
OR event_object_schema = 'auth';

-- Should show: on_auth_user_created on auth.users table

-- ==============================================
-- CHECK 5: Are RLS policies enabled?
-- ==============================================
SELECT 'Checking RLS policies...' as status;

SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual
FROM pg_policies
WHERE tablename = 'users';

-- Should show multiple policies like "Users can insert their own profile"

-- ==============================================
-- CHECK 6: Test if we can manually insert
-- ==============================================
SELECT 'Testing manual insert...' as status;

-- Try to insert a test user directly (this should fail with RLS, which is expected)
-- INSERT INTO public.users (id, email, user_role, created_at)
-- VALUES (gen_random_uuid(), 'test@example.com', 'Passenger'::user_role_enum, NOW());
-- (Don't run this - just for reference)

-- ==============================================
-- RESULTS INTERPRETATION:
-- ==============================================
-- If CHECK 1 fails: Enums don't exist - run MIGRATION_FRESH_START.sql
-- If CHECK 2 fails: Tables don't exist - run MIGRATION_FRESH_START.sql  
-- If CHECK 3 shows wrong columns: Run MIGRATION_FRESH_START.sql
-- If CHECK 4 shows no trigger: Run MIGRATION_FRESH_START.sql
-- If CHECK 5 shows no policies: Run MIGRATION_FRESH_START.sql

