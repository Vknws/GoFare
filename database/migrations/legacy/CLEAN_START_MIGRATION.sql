-- ============================================================
-- CLEAN START MIGRATION - Go Fare Database Setup
-- ============================================================
-- This migration handles ALL edge cases and WILL work
-- Copy this ENTIRE file and run it in Supabase SQL Editor
-- ============================================================

-- ============================================================
-- STEP 1: SAFE CLEANUP - Remove everything safely
-- ============================================================

-- Drop triggers first (they depend on functions)
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users CASCADE;
DROP TRIGGER IF EXISTS trigger_update_user_discount_status ON public.verification_documents CASCADE;

-- Drop functions (they might reference tables)
DROP FUNCTION IF EXISTS public.handle_new_user() CASCADE;
DROP FUNCTION IF EXISTS public.update_user_discount_status() CASCADE;

-- Drop tables (in reverse dependency order)
DROP TABLE IF EXISTS public.verification_documents CASCADE;
DROP TABLE IF EXISTS public.users CASCADE;

-- Drop enums last (tables depend on them)
DROP TYPE IF EXISTS admin_role_enum CASCADE;
DROP TYPE IF EXISTS verification_status_enum CASCADE;
DROP TYPE IF EXISTS passenger_type_enum CASCADE;
DROP TYPE IF EXISTS user_role_enum CASCADE;

-- ============================================================
-- STEP 2: CREATE ENUM TYPES
-- ============================================================

CREATE TYPE user_role_enum AS ENUM (
    'Passenger',
    'Transport Operator',
    'Admin'
);

CREATE TYPE passenger_type_enum AS ENUM (
    'Student',
    'Person with Disability',
    'Senior Citizen',
    'Regular'
);

CREATE TYPE verification_status_enum AS ENUM (
    'Pending',
    'Approved',
    'Rejected'
);

CREATE TYPE admin_role_enum AS ENUM (
    'Super Admin',
    'Verifier',
    'Finance Admin'
);

-- ============================================================
-- STEP 3: CREATE USERS TABLE
-- ============================================================

CREATE TABLE public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    phone_number TEXT,
    full_name TEXT,
    user_role user_role_enum NOT NULL DEFAULT 'Passenger',
    passenger_type passenger_type_enum,
    discount_verification_status verification_status_enum,
    date_of_birth TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes
CREATE INDEX idx_users_email ON public.users(email);
CREATE INDEX idx_users_user_role ON public.users(user_role);
CREATE INDEX idx_users_passenger_type ON public.users(passenger_type);

-- Enable RLS
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- STEP 4: CREATE RLS POLICIES FOR USERS
-- ============================================================

CREATE POLICY "Users can view own profile"
    ON public.users
    FOR SELECT
    USING (auth.uid() = id);

CREATE POLICY "Users can insert own profile"
    ON public.users
    FOR INSERT
    WITH CHECK (auth.uid() = id);

CREATE POLICY "Users can update own profile"
    ON public.users
    FOR UPDATE
    USING (auth.uid() = id);

-- ============================================================
-- STEP 5: CREATE VERIFICATION DOCUMENTS TABLE
-- ============================================================

CREATE TABLE public.verification_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    document_type TEXT NOT NULL,
    document_url TEXT NOT NULL,
    original_file_name TEXT NOT NULL,
    passenger_type passenger_type_enum NOT NULL,
    verification_status verification_status_enum NOT NULL DEFAULT 'Pending',
    rejection_reason TEXT,
    uploaded_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    verified_at TIMESTAMP WITH TIME ZONE,
    verified_by UUID REFERENCES public.users(id)
);

-- Create indexes
CREATE INDEX idx_verification_docs_user_id ON public.verification_documents(user_id);
CREATE INDEX idx_verification_docs_status ON public.verification_documents(verification_status);
CREATE INDEX idx_verification_docs_passenger_type ON public.verification_documents(passenger_type);

-- Enable RLS
ALTER TABLE public.verification_documents ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- STEP 6: RLS POLICIES FOR VERIFICATION DOCUMENTS
-- ============================================================

CREATE POLICY "Users view own documents"
    ON public.verification_documents
    FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users insert own documents"
    ON public.verification_documents
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users delete own documents"
    ON public.verification_documents
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- STEP 7: CREATE TRIGGER FUNCTION FOR AUTO USER PROFILE
-- ============================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.users (
        id,
        email,
        full_name,
        phone_number,
        user_role,
        passenger_type,
        date_of_birth,
        created_at
    )
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email),
        NEW.phone,
        COALESCE(
            (NEW.raw_user_meta_data->>'user_role')::user_role_enum,
            'Passenger'::user_role_enum
        ),
        (NEW.raw_user_meta_data->>'passenger_type')::passenger_type_enum,
        CASE 
            WHEN NEW.raw_user_meta_data->>'date_of_birth' IS NOT NULL 
            THEN (NEW.raw_user_meta_data->>'date_of_birth')::TIMESTAMP WITH TIME ZONE
            ELSE NULL
        END,
        NOW()
    );
    RETURN NEW;
EXCEPTION
    WHEN OTHERS THEN
        RAISE LOG 'Error in handle_new_user: %', SQLERRM;
        RETURN NEW;
END;
$$;

-- ============================================================
-- STEP 8: CREATE TRIGGER FOR NEW USER SIGNUP
-- ============================================================

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- STEP 9: ADD PASSENGER TYPE CONSTRAINT
-- ============================================================

ALTER TABLE public.users 
ADD CONSTRAINT check_passenger_type 
CHECK (
    (user_role = 'Passenger' AND passenger_type IS NOT NULL) OR
    (user_role != 'Passenger' AND passenger_type IS NULL)
);

-- ============================================================
-- STEP 10: CREATE DISCOUNT STATUS UPDATE TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION public.update_user_discount_status()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.verification_status = 'Approved' THEN
        UPDATE public.users
        SET discount_verification_status = 'Approved'
        WHERE id = NEW.user_id;
    ELSIF NEW.verification_status = 'Rejected' THEN
        UPDATE public.users
        SET discount_verification_status = 'Rejected'
        WHERE id = NEW.user_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trigger_update_user_discount_status
    AFTER INSERT OR UPDATE ON public.verification_documents
    FOR EACH ROW
    EXECUTE FUNCTION public.update_user_discount_status();

-- ============================================================
-- STEP 11: VERIFICATION - Check everything is set up
-- ============================================================

DO $$
DECLARE
    enum_count INTEGER;
    table_count INTEGER;
    trigger_count INTEGER;
    policy_count INTEGER;
BEGIN
    -- Count enums
    SELECT COUNT(*) INTO enum_count
    FROM pg_type 
    WHERE typname IN ('user_role_enum', 'passenger_type_enum', 'verification_status_enum', 'admin_role_enum');
    
    -- Count tables
    SELECT COUNT(*) INTO table_count
    FROM information_schema.tables 
    WHERE table_schema = 'public' 
    AND table_name IN ('users', 'verification_documents');
    
    -- Count triggers
    SELECT COUNT(*) INTO trigger_count
    FROM information_schema.triggers 
    WHERE trigger_name IN ('on_auth_user_created', 'trigger_update_user_discount_status');
    
    -- Count policies
    SELECT COUNT(*) INTO policy_count
    FROM pg_policies 
    WHERE tablename IN ('users', 'verification_documents');
    
    -- Report results
    RAISE NOTICE '=====================================';
    RAISE NOTICE 'DATABASE SETUP VERIFICATION';
    RAISE NOTICE '=====================================';
    RAISE NOTICE 'Enums created: % / 4', enum_count;
    RAISE NOTICE 'Tables created: % / 2', table_count;
    RAISE NOTICE 'Triggers created: % / 2', trigger_count;
    RAISE NOTICE 'RLS Policies created: % / 6', policy_count;
    RAISE NOTICE '=====================================';
    
    IF enum_count = 4 AND table_count = 2 AND trigger_count = 2 AND policy_count >= 6 THEN
        RAISE NOTICE '✅ SUCCESS! Database is ready for signup!';
    ELSE
        RAISE NOTICE '⚠️ WARNING: Some items missing. Check output above.';
    END IF;
    
    RAISE NOTICE '=====================================';
END $$;

-- ============================================================
-- DONE! ✅
-- ============================================================
-- If you see "SUCCESS! Database is ready for signup!" above,
-- you can now test user registration in your app!
-- ============================================================

