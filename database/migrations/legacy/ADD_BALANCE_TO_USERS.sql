-- Add balance column to users table
-- Run this in your Supabase SQL Editor

-- Add balance column if it doesn't exist
ALTER TABLE public.users 
ADD COLUMN IF NOT EXISTS balance DECIMAL(10, 2) NOT NULL DEFAULT 0.00;

-- Add index for balance queries
CREATE INDEX IF NOT EXISTS idx_users_balance ON public.users(balance);

-- Update RLS policy to allow users to update their own balance
-- (The existing update policy should already cover this, but let's make sure)
-- Users can already update their own profile, which includes balance

-- Optional: Set initial balance for existing users (if you want)
-- UPDATE public.users SET balance = 0.00 WHERE balance IS NULL;

