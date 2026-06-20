-- Migration: Add verification documents table and storage for discount verification
-- Run this after supabase_migration_add_passenger_type.sql

-- Step 1: Create verification status enum if it doesn't exist
DO $$ BEGIN
    CREATE TYPE verification_status_enum AS ENUM ('pending', 'approved', 'rejected');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- Step 2: Create verification_documents table
CREATE TABLE IF NOT EXISTS verification_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    document_type TEXT NOT NULL, -- 'pwd_id', 'senior_id', 'student_id', 'matriculation_form'
    document_url TEXT NOT NULL,
    original_file_name TEXT NOT NULL,
    passenger_type passenger_type_enum NOT NULL,
    verification_status verification_status_enum NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    uploaded_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    verified_at TIMESTAMP WITH TIME ZONE,
    verified_by UUID REFERENCES users(id)
);

-- Step 3: Add indexes for better query performance
CREATE INDEX IF NOT EXISTS idx_verification_documents_user_id 
    ON verification_documents(user_id);
CREATE INDEX IF NOT EXISTS idx_verification_documents_status 
    ON verification_documents(verification_status);
CREATE INDEX IF NOT EXISTS idx_verification_documents_passenger_type 
    ON verification_documents(passenger_type);

-- Step 4: Add discount_verification_status column to users table
DO $$ BEGIN
    ALTER TABLE users ADD COLUMN discount_verification_status verification_status_enum;
EXCEPTION
    WHEN duplicate_column THEN null;
END $$;

-- Step 5: Create a function to update user discount status when documents are approved
CREATE OR REPLACE FUNCTION update_user_discount_status()
RETURNS TRIGGER AS $$
BEGIN
    -- When a document is approved, update the user's discount_verification_status
    IF NEW.verification_status = 'approved' AND 
       (OLD.verification_status IS NULL OR OLD.verification_status != 'approved') THEN
        UPDATE users
        SET discount_verification_status = 'approved'
        WHERE id = NEW.user_id;
    END IF;
    
    -- When a document is rejected, update status
    IF NEW.verification_status = 'rejected' AND 
       (OLD.verification_status IS NULL OR OLD.verification_status != 'rejected') THEN
        UPDATE users
        SET discount_verification_status = 'rejected'
        WHERE id = NEW.user_id;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Step 6: Create trigger to auto-update user status
DROP TRIGGER IF EXISTS trigger_update_user_discount_status ON verification_documents;
CREATE TRIGGER trigger_update_user_discount_status
    AFTER INSERT OR UPDATE ON verification_documents
    FOR EACH ROW
    EXECUTE FUNCTION update_user_discount_status();

-- Step 7: Enable Row Level Security
ALTER TABLE verification_documents ENABLE ROW LEVEL SECURITY;

-- Step 8: RLS Policies for users
CREATE POLICY "Users can view their own documents"
    ON verification_documents FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own documents"
    ON verification_documents FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can delete their own documents"
    ON verification_documents FOR DELETE
    USING (auth.uid() = user_id);

-- Step 9: RLS Policies for admins
CREATE POLICY "Admins can view all documents"
    ON verification_documents FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM users 
            WHERE id = auth.uid() AND user_role = 'admin'::user_role_enum
        )
    );

CREATE POLICY "Admins can update all documents"
    ON verification_documents FOR UPDATE
    USING (
        EXISTS (
            SELECT 1 FROM users 
            WHERE id = auth.uid() AND user_role = 'admin'::user_role_enum
        )
    );

-- Verification queries (optional - uncomment to run)
-- SELECT * FROM verification_documents;
-- SELECT column_name, data_type FROM information_schema.columns WHERE table_name = 'verification_documents';
-- SELECT column_name, data_type FROM information_schema.columns WHERE table_name = 'users' AND column_name = 'discount_verification_status';

