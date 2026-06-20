-- Safe migration for spending_history table
-- This script checks existing structure and creates/updates as needed
-- Run this in your Supabase SQL Editor

-- First, check if table exists and what columns it has
DO $$ 
BEGIN
    -- Create table if it doesn't exist
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.tables 
        WHERE table_schema = 'public' 
        AND table_name = 'spending_history'
    ) THEN
        CREATE TABLE public.spending_history (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
            transaction_type VARCHAR(20) NOT NULL, -- 'reload', 'fare', 'tap_in', 'rate_per_km'
            amount DECIMAL(10, 2) NOT NULL,
            description TEXT,
            vehicle_id VARCHAR(50),
            card_id VARCHAR(20),
            timestamp TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
        );
        
        RAISE NOTICE 'Table spending_history created successfully';
    ELSE
        RAISE NOTICE 'Table spending_history already exists, checking columns...';
        
        -- Add missing columns if table exists
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'user_id'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
            RAISE NOTICE 'Added user_id column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'transaction_type'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN transaction_type VARCHAR(20);
            RAISE NOTICE 'Added transaction_type column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'amount'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN amount DECIMAL(10, 2);
            RAISE NOTICE 'Added amount column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'description'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN description TEXT;
            RAISE NOTICE 'Added description column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'vehicle_id'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN vehicle_id VARCHAR(50);
            RAISE NOTICE 'Added vehicle_id column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'card_id'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN card_id VARCHAR(20);
            RAISE NOTICE 'Added card_id column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'timestamp'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW();
            RAISE NOTICE 'Added timestamp column';
        END IF;
        
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'public' 
            AND table_name = 'spending_history' 
            AND column_name = 'created_at'
        ) THEN
            ALTER TABLE public.spending_history 
            ADD COLUMN created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
            RAISE NOTICE 'Added created_at column';
        END IF;
    END IF;
END $$;

-- Create indexes (with IF NOT EXISTS)
CREATE INDEX IF NOT EXISTS idx_spending_history_user_id ON public.spending_history(user_id);
CREATE INDEX IF NOT EXISTS idx_spending_history_timestamp ON public.spending_history(timestamp);
CREATE INDEX IF NOT EXISTS idx_spending_history_type ON public.spending_history(transaction_type);
CREATE INDEX IF NOT EXISTS idx_spending_history_card_id ON public.spending_history(card_id);

-- Enable Row Level Security
ALTER TABLE public.spending_history ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist (to avoid conflicts)
DROP POLICY IF EXISTS "Users can view own spending history" ON public.spending_history;
DROP POLICY IF EXISTS "Users can insert own spending history" ON public.spending_history;
DROP POLICY IF EXISTS "Operators can view all spending history" ON public.spending_history;

-- RLS Policy: Users can view their own spending history
CREATE POLICY "Users can view own spending history"
    ON public.spending_history
    FOR SELECT
    USING (auth.uid() = user_id);

-- RLS Policy: Users can insert their own spending history
CREATE POLICY "Users can insert own spending history"
    ON public.spending_history
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

-- RLS Policy: Transport operators and admins can view all spending history
CREATE POLICY "Operators can view all spending history"
    ON public.spending_history
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users
            WHERE users.id = auth.uid()
            AND users.user_role IN ('Transport Operator', 'Admin')
        )
    );

