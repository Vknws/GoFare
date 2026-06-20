-- Geofences Table Creation
-- Run this in your Supabase SQL Editor
-- This table stores geofence boundaries for bus stops, terminals, depots, etc.

-- 1. Create geofences table
CREATE TABLE IF NOT EXISTS geofences (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    type TEXT NOT NULL, -- 'bus_stop', 'terminal', 'depot', 'restricted_area', 'custom'
    shape JSONB NOT NULL, -- Stores shape data (circular or polygonal)
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE,
    metadata JSONB -- Additional metadata (optional)
);

-- 2. Add check constraint for geofence type
ALTER TABLE geofences
ADD CONSTRAINT check_geofence_type 
CHECK (type IN ('bus_stop', 'terminal', 'depot', 'restricted_area', 'fare_zone', 'custom'));

-- 3. Add check constraint for shape type
-- Shape JSONB must contain a 'type' field that is either 'circular' or 'polygonal'
-- For circular: {type: 'circular', center_latitude: number, center_longitude: number, radius_meters: number}
-- For polygonal: {type: 'polygonal', coordinates: [{latitude: number, longitude: number}, ...]}
ALTER TABLE geofences
ADD CONSTRAINT check_shape_type 
CHECK (
    (shape->>'type' = 'circular' AND 
     shape ? 'center_latitude' AND 
     shape ? 'center_longitude' AND 
     shape ? 'radius_meters') OR
    (shape->>'type' = 'polygonal' AND 
     shape ? 'coordinates' AND 
     jsonb_typeof(shape->'coordinates') = 'array')
);

-- 4. Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_geofences_type ON geofences(type);
CREATE INDEX IF NOT EXISTS idx_geofences_is_active ON geofences(is_active);
CREATE INDEX IF NOT EXISTS idx_geofences_created_at ON geofences(created_at DESC);

-- 5. Create GIN index for JSONB shape queries (for spatial queries)
CREATE INDEX IF NOT EXISTS idx_geofences_shape_gin ON geofences USING GIN (shape);

-- 6. Enable Row Level Security
ALTER TABLE geofences ENABLE ROW LEVEL SECURITY;

-- 7. Create RLS policies

-- Policy: All authenticated users can view active geofences
CREATE POLICY "Authenticated users can view active geofences" 
ON geofences FOR SELECT 
TO authenticated 
USING (is_active = true);

-- Policy: Admins and Transport Operators can view all geofences (including inactive)
CREATE POLICY "Admins and Operators can view all geofences" 
ON geofences FOR SELECT 
TO authenticated 
USING (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role IN ('Admin', 'Transport Operator')
    )
);

-- Policy: Admins can insert geofences
CREATE POLICY "Admins can insert geofences" 
ON geofences FOR INSERT 
TO authenticated 
WITH CHECK (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
);

-- Policy: Admins can update geofences
CREATE POLICY "Admins can update geofences" 
ON geofences FOR UPDATE 
TO authenticated 
USING (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
);

-- Policy: Admins can delete geofences
CREATE POLICY "Admins can delete geofences" 
ON geofences FOR DELETE 
TO authenticated 
USING (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
);

-- 8. Create function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION update_geofences_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 9. Create trigger to automatically update updated_at
CREATE TRIGGER trigger_update_geofences_updated_at
    BEFORE UPDATE ON geofences
    FOR EACH ROW
    EXECUTE FUNCTION update_geofences_updated_at();

-- 10. Insert example geofences (optional - remove if you don't want sample data)
-- Example 1: Circular geofence (bus stop)
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'bus_stop_001',
    'Main Terminal Bus Stop',
    'bus_stop',
    '{
        "type": "circular",
        "center_latitude": 14.5995,
        "center_longitude": 120.9842,
        "radius_meters": 50.0
    }'::jsonb,
    'Main bus terminal stop',
    true
) ON CONFLICT (id) DO NOTHING;

-- Example 2: Polygonal geofence (terminal area)
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'terminal_001',
    'City Terminal Area',
    'terminal',
    '{
        "type": "polygonal",
        "coordinates": [
            {"latitude": 14.5995, "longitude": 120.9842},
            {"latitude": 14.6000, "longitude": 120.9842},
            {"latitude": 14.6000, "longitude": 120.9850},
            {"latitude": 14.5995, "longitude": 120.9850}
        ]
    }'::jsonb,
    'City terminal area boundary',
    true
) ON CONFLICT (id) DO NOTHING;

-- Verification query
SELECT 
    id,
    name,
    type,
    shape->>'type' as shape_type,
    is_active,
    created_at
FROM geofences
ORDER BY created_at DESC;

