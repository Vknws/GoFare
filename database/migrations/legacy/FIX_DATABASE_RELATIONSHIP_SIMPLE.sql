-- Simplified Database Relationship Fix
-- This script fixes the relationship issue without creating unnecessary tables

-- Check if user_locations table exists and its current structure
SELECT column_name, data_type, is_nullable 
FROM information_schema.columns 
WHERE table_name = 'user_locations' 
ORDER BY ordinal_position;

-- If user_locations table doesn't exist, create it with proper structure
CREATE TABLE IF NOT EXISTS user_locations (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    is_tracking BOOLEAN NOT NULL DEFAULT false,
    last_updated TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id)
);

-- Create location_history table if it doesn't exist
CREATE TABLE IF NOT EXISTS location_history (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    accuracy DECIMAL(8, 2),
    speed DECIMAL(8, 2),
    heading DECIMAL(8, 2)
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_user_locations_user_id ON user_locations(user_id);
CREATE INDEX IF NOT EXISTS idx_user_locations_last_updated ON user_locations(last_updated);
CREATE INDEX IF NOT EXISTS idx_location_history_user_id ON location_history(user_id);
CREATE INDEX IF NOT EXISTS idx_location_history_timestamp ON location_history(timestamp);

-- Enable Row Level Security
ALTER TABLE user_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE location_history ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view all locations" ON user_locations;
DROP POLICY IF EXISTS "Users can update their own location" ON user_locations;
DROP POLICY IF EXISTS "Users can insert their own location" ON user_locations;
DROP POLICY IF EXISTS "Users can view all location history" ON location_history;
DROP POLICY IF EXISTS "Users can insert their own location history" ON location_history;

-- Create RLS policies for user_locations
CREATE POLICY "Users can view all locations" 
ON user_locations FOR SELECT 
TO authenticated 
USING (true);

CREATE POLICY "Users can update their own location" 
ON user_locations FOR UPDATE 
TO authenticated 
USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own location" 
ON user_locations FOR INSERT 
TO authenticated 
WITH CHECK (auth.uid() = user_id);

-- Create RLS policies for location_history
CREATE POLICY "Users can view all location history" 
ON location_history FOR SELECT 
TO authenticated 
USING (true);

CREATE POLICY "Users can insert their own location history" 
ON location_history FOR INSERT 
TO authenticated 
WITH CHECK (auth.uid() = user_id);

-- Create function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Create trigger for user_locations
DROP TRIGGER IF EXISTS update_user_locations_updated_at ON user_locations;
CREATE TRIGGER update_user_locations_updated_at 
    BEFORE UPDATE ON user_locations 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column();

-- Insert sample data for testing (optional)
INSERT INTO user_locations (user_id, latitude, longitude, is_tracking) VALUES
('53983e81-7441-4fb1-bf14-01f8c2883dd4', 14.5995, 120.9842, true) -- Manila coordinates
ON CONFLICT (user_id) DO UPDATE SET
    latitude = EXCLUDED.latitude,
    longitude = EXCLUDED.longitude,
    is_tracking = EXCLUDED.is_tracking,
    last_updated = NOW();

-- Verify the setup
SELECT 'user_locations' as table_name, COUNT(*) as total_records FROM user_locations;
SELECT 'location_history' as table_name, COUNT(*) as total_records FROM location_history;

-- Test the relationship by joining with auth.users
SELECT 
    ul.id,
    ul.user_id,
    au.email,
    ul.latitude,
    ul.longitude,
    ul.last_updated
FROM user_locations ul
LEFT JOIN auth.users au ON ul.user_id = au.id
LIMIT 5;
