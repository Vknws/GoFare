-- Location Tracking Database Schema
-- Run this in your Supabase SQL Editor

-- 1. Create user_locations table for current locations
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

-- 2. Create location_history table for tracking history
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

-- 3. Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_user_locations_user_id ON user_locations(user_id);
CREATE INDEX IF NOT EXISTS idx_user_locations_tracking ON user_locations(is_tracking);
CREATE INDEX IF NOT EXISTS idx_location_history_user_id ON location_history(user_id);
CREATE INDEX IF NOT EXISTS idx_location_history_timestamp ON location_history(timestamp);

-- 4. Enable Row Level Security
ALTER TABLE user_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE location_history ENABLE ROW LEVEL SECURITY;

-- 5. Create RLS policies for user_locations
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

-- 6. Create RLS policies for location_history
CREATE POLICY "Users can view all location history" 
ON location_history FOR SELECT 
TO authenticated 
USING (true);

CREATE POLICY "Users can insert their own location history" 
ON location_history FOR INSERT 
TO authenticated 
WITH CHECK (auth.uid() = user_id);

-- 7. Create function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- 8. Create trigger for user_locations
CREATE TRIGGER update_user_locations_updated_at 
    BEFORE UPDATE ON user_locations 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column();

-- 9. Insert sample data (optional)
-- INSERT INTO user_locations (user_id, latitude, longitude, is_tracking) VALUES
-- ('your-user-id-here', 14.5995, 120.9842, true); -- Manila coordinates

-- 10. Verify the setup
SELECT 'user_locations' as table_name, COUNT(*) as total_records FROM user_locations;
SELECT 'location_history' as table_name, COUNT(*) as total_records FROM location_history;
