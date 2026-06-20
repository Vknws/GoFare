-- Fare Matrix Table Creation
-- Run this in your Supabase SQL Editor
-- This table stores fare matrix configurations with implementation dates

-- 1. Create fare_matrix table
CREATE TABLE IF NOT EXISTS fare_matrix (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    base_fare DECIMAL(10, 2) NOT NULL CHECK (base_fare > 0),
    rate_per_km DECIMAL(10, 2) NOT NULL CHECK (rate_per_km >= 0),
    implementation_date TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    is_active BOOLEAN NOT NULL DEFAULT false,
    created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    description TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 2. Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_fare_matrix_is_active ON fare_matrix(is_active);
CREATE INDEX IF NOT EXISTS idx_fare_matrix_implementation_date ON fare_matrix(implementation_date DESC);
CREATE INDEX IF NOT EXISTS idx_fare_matrix_created_at ON fare_matrix(created_at DESC);

-- 3. Create unique constraint to ensure only one active fare matrix at a time
-- This will be enforced by application logic, but we can add a partial unique index
CREATE UNIQUE INDEX IF NOT EXISTS idx_fare_matrix_single_active 
ON fare_matrix(is_active) 
WHERE is_active = true;

-- 4. Enable Row Level Security
ALTER TABLE fare_matrix ENABLE ROW LEVEL SECURITY;

-- 5. Create RLS policies

-- Policy: All authenticated users can view active fare matrix
CREATE POLICY "Authenticated users can view active fare matrix" 
ON fare_matrix FOR SELECT 
TO authenticated 
USING (is_active = true);

-- Policy: Admins and Transport Operators can view all fare matrices (including inactive)
CREATE POLICY "Admins and Operators can view all fare matrices" 
ON fare_matrix FOR SELECT 
TO authenticated 
USING (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role IN ('Admin', 'Transport Operator')
    )
);

-- Policy: Admins can insert fare matrices
CREATE POLICY "Admins can insert fare matrices" 
ON fare_matrix FOR INSERT 
TO authenticated 
WITH CHECK (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
);

-- Policy: Admins can update fare matrices
CREATE POLICY "Admins can update fare matrices" 
ON fare_matrix FOR UPDATE 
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

-- Policy: Admins can delete fare matrices (for cleanup purposes)
CREATE POLICY "Admins can delete fare matrices" 
ON fare_matrix FOR DELETE 
TO authenticated 
USING (
    EXISTS (
        SELECT 1 FROM users 
        WHERE users.id = auth.uid() 
        AND users.user_role = 'Admin'
    )
);

-- 6. Create function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION update_fare_matrix_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 7. Create trigger to automatically update updated_at
CREATE TRIGGER trigger_update_fare_matrix_updated_at
    BEFORE UPDATE ON fare_matrix
    FOR EACH ROW
    EXECUTE FUNCTION update_fare_matrix_updated_at();

-- 8. Insert default fare matrix (optional - remove if you don't want default data)
-- This will be the initial active fare matrix
INSERT INTO fare_matrix (base_fare, rate_per_km, implementation_date, is_active, description)
VALUES (
    12.00,
    2.50,
    NOW(),
    true,
    'Default fare matrix - Initial implementation'
) ON CONFLICT DO NOTHING;

-- 9. Verification query
SELECT 
    id,
    base_fare,
    rate_per_km,
    implementation_date,
    is_active,
    created_by,
    description,
    created_at
FROM fare_matrix
ORDER BY implementation_date DESC;

