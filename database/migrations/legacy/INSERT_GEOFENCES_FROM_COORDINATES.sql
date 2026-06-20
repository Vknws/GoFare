-- Helper Script: Insert Geofences from Coordinate Data
-- 
-- This script helps you insert geofences into the database using your coordinate data.
-- 
-- USAGE INSTRUCTIONS:
-- 1. Replace the example data below with your actual coordinates
-- 2. Choose the appropriate geofence type (bus_stop, terminal, depot, etc.)
-- 3. Choose shape type: 'circular' (for radius-based) or 'polygonal' (for area-based)
-- 4. Run this script in Supabase SQL Editor
--
-- ============================================================================

-- EXAMPLE 1: Circular Geofence (Bus Stop)
-- Use this format when you have a center point and radius
-- Replace the values with your actual coordinates

INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'bus_stop_001',  -- Unique ID for this geofence
    'Main Terminal Bus Stop',  -- Name of the location
    'bus_stop',  -- Type: bus_stop, terminal, depot, restricted_area, fare_zone, custom
    '{
        "type": "circular",
        "center_latitude": 14.5995,  -- Replace with your latitude
        "center_longitude": 120.9842,  -- Replace with your longitude
        "radius_meters": 50.0  -- Radius in meters (e.g., 50m = 50 meters)
    }'::jsonb,
    'Main bus terminal stop',  -- Optional description
    true  -- Set to true to activate, false to deactivate
) ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    type = EXCLUDED.type,
    shape = EXCLUDED.shape,
    description = EXCLUDED.description,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();

-- ============================================================================

-- EXAMPLE 2: Polygonal Geofence (Terminal Area)
-- Use this format when you have multiple coordinates forming a polygon
-- Replace the coordinates array with your actual polygon points

INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'terminal_001',  -- Unique ID
    'City Terminal Area',  -- Name
    'terminal',  -- Type
    '{
        "type": "polygonal",
        "coordinates": [
            {"latitude": 14.5995, "longitude": 120.9842},  -- Point 1
            {"latitude": 14.6000, "longitude": 120.9842},  -- Point 2
            {"latitude": 14.6000, "longitude": 120.9850},  -- Point 3
            {"latitude": 14.5995, "longitude": 120.9850}   -- Point 4 (closes polygon)
        ]
    }'::jsonb,
    'City terminal area boundary',
    true
) ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    type = EXCLUDED.type,
    shape = EXCLUDED.shape,
    description = EXCLUDED.description,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();

-- ============================================================================

-- BULK INSERT TEMPLATE
-- Copy and modify this template for each geofence you want to insert

/*
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES 
    -- Geofence 1
    (
        'geofence_id_1',
        'Geofence Name 1',
        'bus_stop',  -- or 'terminal', 'depot', 'restricted_area', 'fare_zone', 'custom'
        '{
            "type": "circular",  -- or "polygonal"
            "center_latitude": YOUR_LATITUDE,
            "center_longitude": YOUR_LONGITUDE,
            "radius_meters": YOUR_RADIUS
        }'::jsonb,
        'Optional description',
        true
    ),
    -- Geofence 2
    (
        'geofence_id_2',
        'Geofence Name 2',
        'terminal',
        '{
            "type": "polygonal",
            "coordinates": [
                {"latitude": LAT1, "longitude": LON1},
                {"latitude": LAT2, "longitude": LON2},
                {"latitude": LAT3, "longitude": LON3},
                {"latitude": LAT4, "longitude": LON4}
            ]
        }'::jsonb,
        'Optional description',
        true
    )
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    type = EXCLUDED.type,
    shape = EXCLUDED.shape,
    description = EXCLUDED.description,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();
*/

-- ============================================================================

-- VERIFICATION QUERIES
-- Run these after inserting to verify your geofences

-- View all active geofences
SELECT 
    id,
    name,
    type,
    shape->>'type' as shape_type,
    CASE 
        WHEN shape->>'type' = 'circular' THEN 
            CONCAT('Center: (', shape->>'center_latitude', ', ', shape->>'center_longitude', '), Radius: ', shape->>'radius_meters', 'm')
        WHEN shape->>'type' = 'polygonal' THEN 
            CONCAT('Polygon with ', jsonb_array_length(shape->'coordinates'), ' points')
    END as shape_info,
    description,
    is_active,
    created_at
FROM geofences
ORDER BY created_at DESC;

-- View circular geofences only
SELECT 
    id,
    name,
    type,
    (shape->>'center_latitude')::numeric as center_lat,
    (shape->>'center_longitude')::numeric as center_lon,
    (shape->>'radius_meters')::numeric as radius_m
FROM geofences
WHERE shape->>'type' = 'circular'
AND is_active = true;

-- View polygonal geofences only
SELECT 
    id,
    name,
    type,
    shape->'coordinates' as coordinates,
    jsonb_array_length(shape->'coordinates') as point_count
FROM geofences
WHERE shape->>'type' = 'polygonal'
AND is_active = true;

-- ============================================================================

-- HELPER: Convert CSV coordinates to SQL INSERT statements
-- If you have coordinates in CSV format like:
--   name,type,lat1,lon1,lat2,lon2,lat3,lon3,lat4,lon4
-- You can use this template to generate INSERT statements

