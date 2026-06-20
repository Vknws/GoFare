-- Diagnostic query to check spending_history table structure
-- Run this first to see what columns exist

-- Check if table exists
SELECT 
    table_name,
    table_schema
FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name = 'spending_history';

-- Check what columns exist in the table
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'spending_history'
ORDER BY ordinal_position;

