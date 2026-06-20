-- Add geofence_name column to spending_history table
-- Run this in your Supabase SQL Editor

-- Add geofence_name column if it doesn't exist
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' 
        AND table_name = 'spending_history' 
        AND column_name = 'geofence_name'
    ) THEN
        ALTER TABLE public.spending_history 
        ADD COLUMN geofence_name VARCHAR(255);
        RAISE NOTICE 'Added geofence_name column to spending_history table';
    ELSE
        RAISE NOTICE 'geofence_name column already exists in spending_history table';
    END IF;
END $$;

-- Create index for better query performance (optional but recommended)
CREATE INDEX IF NOT EXISTS idx_spending_history_geofence_name 
ON public.spending_history(geofence_name);

-- Verify the column was added
SELECT 
    column_name, 
    data_type, 
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' 
    AND table_name = 'spending_history'
    AND column_name = 'geofence_name';

