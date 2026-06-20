-- Create daily_assignment_log table
-- This table stores daily assignments of drivers, PAOs, and vehicles

CREATE TABLE IF NOT EXISTS daily_assignment_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_name TEXT NOT NULL,
  pao_name TEXT NOT NULL,
  vehicle_number TEXT NOT NULL,
  operator_id UUID REFERENCES users(id) ON DELETE SET NULL,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create index on vehicle_number for faster queries
CREATE INDEX IF NOT EXISTS idx_daily_assignment_log_vehicle_number 
  ON daily_assignment_log(vehicle_number);

-- Create index on operator_id for faster queries
CREATE INDEX IF NOT EXISTS idx_daily_assignment_log_operator_id 
  ON daily_assignment_log(operator_id);

-- Create index on assigned_at for date range queries
CREATE INDEX IF NOT EXISTS idx_daily_assignment_log_assigned_at 
  ON daily_assignment_log(assigned_at DESC);

-- Drop trigger first (it depends on the function)
DROP TRIGGER IF EXISTS trigger_update_daily_assignment_log_updated_at ON daily_assignment_log;

-- Drop function if it exists (for re-running migration)
DROP FUNCTION IF EXISTS update_daily_assignment_log_updated_at();

-- Create a function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION update_daily_assignment_log_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create trigger to automatically update updated_at
CREATE TRIGGER trigger_update_daily_assignment_log_updated_at
  BEFORE UPDATE ON daily_assignment_log
  FOR EACH ROW
  EXECUTE FUNCTION update_daily_assignment_log_updated_at();

-- Enable Row Level Security (RLS)
ALTER TABLE daily_assignment_log ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist (for re-running migration)
DROP POLICY IF EXISTS "Transport Operators can insert assignments" ON daily_assignment_log;
DROP POLICY IF EXISTS "Transport Operators can view their assignments" ON daily_assignment_log;
DROP POLICY IF EXISTS "Admins can view all assignments" ON daily_assignment_log;
DROP POLICY IF EXISTS "Admins can insert assignments" ON daily_assignment_log;

-- Policy: Allow Transport Operators to insert their own assignments
CREATE POLICY "Transport Operators can insert assignments"
  ON daily_assignment_log
  FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM users
      WHERE users.id = auth.uid()
      AND users.user_role = 'Transport Operator'
    )
  );

-- Policy: Allow Transport Operators to view their own assignments
CREATE POLICY "Transport Operators can view their assignments"
  ON daily_assignment_log
  FOR SELECT
  TO authenticated
  USING (
    operator_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM users
      WHERE users.id = auth.uid()
      AND users.user_role IN ('Transport Operator', 'Admin')
    )
  );

-- Policy: Allow Admins to view all assignments
CREATE POLICY "Admins can view all assignments"
  ON daily_assignment_log
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM users
      WHERE users.id = auth.uid()
      AND users.user_role = 'Admin'
    )
  );

-- Policy: Allow Admins to insert assignments
CREATE POLICY "Admins can insert assignments"
  ON daily_assignment_log
  FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM users
      WHERE users.id = auth.uid()
      AND users.user_role = 'Admin'
    )
  );

-- Add comments for documentation
COMMENT ON TABLE daily_assignment_log IS 'Stores daily assignments of drivers, PAOs, and vehicles';
COMMENT ON COLUMN daily_assignment_log.driver_name IS 'Full name of the driver assigned';
COMMENT ON COLUMN daily_assignment_log.pao_name IS 'Full name of the Passenger Assistant Officer (PAO) assigned';
COMMENT ON COLUMN daily_assignment_log.vehicle_number IS 'Vehicle number/identifier (e.g., JEEP-001)';
COMMENT ON COLUMN daily_assignment_log.operator_id IS 'ID of the transport operator who created this assignment';
COMMENT ON COLUMN daily_assignment_log.assigned_at IS 'Timestamp when the assignment was created';

