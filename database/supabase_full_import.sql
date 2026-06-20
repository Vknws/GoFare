-- =============================================================================
-- Go Fare — Supabase full database import (greenfield)
-- =============================================================================
-- Run once in Supabase Dashboard → SQL → New query (empty project or dev reset).
--
-- WARNING: This script DROPS public Go Fare tables, types, and auth signup
-- trigger helpers listed below. Do NOT run on production data you need to keep.
--
-- After import: set SUPABASE_URL and SUPABASE_ANON_KEY in app .env; configure
-- Storage buckets/policies for verification documents separately if needed.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1) Tear down (Go Fare objects only)
-- -----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

DROP TRIGGER IF EXISTS trigger_update_user_discount_status ON public.verification_documents;
DROP TRIGGER IF EXISTS trigger_update_daily_assignment_log_updated_at ON public.daily_assignment_log;
DROP TRIGGER IF EXISTS trigger_update_geofences_updated_at ON public.geofences;
DROP TRIGGER IF EXISTS trigger_update_fare_matrix_updated_at ON public.fare_matrix;
DROP TRIGGER IF EXISTS update_user_locations_updated_at ON public.user_locations;

DROP TABLE IF EXISTS public.rfid_transactions CASCADE;
DROP TABLE IF EXISTS public.user_rfid_cards CASCADE;
DROP TABLE IF EXISTS public.spending_history CASCADE;
DROP TABLE IF EXISTS public.location_history CASCADE;
DROP TABLE IF EXISTS public.user_locations CASCADE;
DROP TABLE IF EXISTS public.daily_assignment_log CASCADE;
DROP TABLE IF EXISTS public.fare_matrix CASCADE;
DROP TABLE IF EXISTS public.geofences CASCADE;
DROP TABLE IF EXISTS public.verification_documents CASCADE;
DROP TABLE IF EXISTS public.users CASCADE;
DROP TABLE IF EXISTS public.rfid_cards CASCADE;

DROP FUNCTION IF EXISTS public.handle_new_user() CASCADE;
DROP FUNCTION IF EXISTS public.update_user_discount_status() CASCADE;
DROP FUNCTION IF EXISTS public.is_admin() CASCADE;
DROP FUNCTION IF EXISTS public.update_daily_assignment_log_updated_at() CASCADE;
DROP FUNCTION IF EXISTS public.update_geofences_updated_at() CASCADE;
DROP FUNCTION IF EXISTS public.update_fare_matrix_updated_at() CASCADE;
DROP FUNCTION IF EXISTS public.update_updated_at_column() CASCADE;

DROP TYPE IF EXISTS public.admin_role_enum CASCADE;
DROP TYPE IF EXISTS public.verification_status_enum CASCADE;
DROP TYPE IF EXISTS public.passenger_type_enum CASCADE;
DROP TYPE IF EXISTS public.user_role_enum CASCADE;

-- -----------------------------------------------------------------------------
-- 2) Enum types (must match lib/core/constants/app_enums.dart labels)
-- -----------------------------------------------------------------------------
CREATE TYPE public.user_role_enum AS ENUM (
    'Passenger',
    'Transport Operator',
    'Admin'
);

CREATE TYPE public.passenger_type_enum AS ENUM (
    'Student',
    'Person with Disability',
    'Senior Citizen',
    'Regular'
);

CREATE TYPE public.verification_status_enum AS ENUM (
    'Pending',
    'Approved',
    'Rejected'
);

CREATE TYPE public.admin_role_enum AS ENUM (
    'Super Admin',
    'Verifier',
    'Finance Admin'
);

-- -----------------------------------------------------------------------------
-- 3) users (profile; id mirrors auth.users)
-- -----------------------------------------------------------------------------
CREATE TABLE public.users (
    id UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    phone_number TEXT,
    full_name TEXT,
    user_role public.user_role_enum NOT NULL DEFAULT 'Passenger',
    passenger_type public.passenger_type_enum,
    discount_verification_status public.verification_status_enum,
    date_of_birth TIMESTAMPTZ,
    balance NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_users_email ON public.users (email);
CREATE INDEX idx_users_user_role ON public.users (user_role);
CREATE INDEX idx_users_passenger_type ON public.users (passenger_type);
CREATE INDEX idx_users_balance ON public.users (balance);

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own profile"
    ON public.users FOR SELECT
    USING (auth.uid() = id);

CREATE POLICY "Users can insert own profile"
    ON public.users FOR INSERT
    WITH CHECK (auth.uid() = id);

CREATE POLICY "Users can update own profile"
    ON public.users FOR UPDATE
    USING (auth.uid() = id);

ALTER TABLE public.users
    ADD CONSTRAINT check_passenger_type CHECK (
        (user_role = 'Passenger' AND passenger_type IS NOT NULL)
        OR (user_role <> 'Passenger' AND passenger_type IS NULL)
    );

-- -----------------------------------------------------------------------------
-- 4) verification_documents
-- -----------------------------------------------------------------------------
CREATE TABLE public.verification_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
    document_type TEXT NOT NULL,
    document_url TEXT NOT NULL,
    original_file_name TEXT NOT NULL,
    passenger_type public.passenger_type_enum NOT NULL,
    verification_status public.verification_status_enum NOT NULL DEFAULT 'Pending',
    rejection_reason TEXT,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    verified_at TIMESTAMPTZ,
    verified_by UUID REFERENCES public.users (id)
);

CREATE INDEX idx_verification_docs_user_id ON public.verification_documents (user_id);
CREATE INDEX idx_verification_docs_status ON public.verification_documents (verification_status);
CREATE INDEX idx_verification_docs_passenger_type ON public.verification_documents (passenger_type);

ALTER TABLE public.verification_documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users view own documents"
    ON public.verification_documents FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users insert own documents"
    ON public.verification_documents FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users delete own documents"
    ON public.verification_documents FOR DELETE
    USING (auth.uid() = user_id);

-- -----------------------------------------------------------------------------
-- 5) Admin helper + policies (avoids RLS recursion on users)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COALESCE(
        (SELECT user_role FROM public.users WHERE id = auth.uid()) = 'Admin'::public.user_role_enum,
        false
    );
$$;

ALTER FUNCTION public.is_admin() OWNER TO postgres;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO service_role;

CREATE POLICY "Admins can view all users"
    ON public.users FOR SELECT
    USING (public.is_admin());

CREATE POLICY "Admins can update all users"
    ON public.users FOR UPDATE
    USING (public.is_admin());

CREATE POLICY "Admins can view all verification documents"
    ON public.verification_documents FOR SELECT
    USING (public.is_admin());

CREATE POLICY "Admins can update all verification documents"
    ON public.verification_documents FOR UPDATE
    USING (public.is_admin());

-- -----------------------------------------------------------------------------
-- 6) Auth trigger: create public.users row on signup
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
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
            (NEW.raw_user_meta_data->>'user_role')::public.user_role_enum,
            'Passenger'::public.user_role_enum
        ),
        (NEW.raw_user_meta_data->>'passenger_type')::public.passenger_type_enum,
        CASE
            WHEN NEW.raw_user_meta_data->>'date_of_birth' IS NOT NULL
                THEN (NEW.raw_user_meta_data->>'date_of_birth')::TIMESTAMPTZ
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

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_user();

-- -----------------------------------------------------------------------------
-- 7) Discount status sync from verification_documents
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.update_user_discount_status()
RETURNS TRIGGER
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

-- -----------------------------------------------------------------------------
-- 8) RFID catalog + links (matches SupabaseRFIDRepository)
-- -----------------------------------------------------------------------------
CREATE TABLE public.rfid_cards (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    card_id VARCHAR(20) UNIQUE NOT NULL,
    card_type VARCHAR(50) DEFAULT 'RFID',
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE public.user_rfid_cards (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    card_id VARCHAR(20) NOT NULL REFERENCES public.rfid_cards (card_id) ON DELETE CASCADE,
    linked_at TIMESTAMPTZ DEFAULT NOW(),
    is_active BOOLEAN DEFAULT TRUE,
    last_used_at TIMESTAMPTZ,
    UNIQUE (user_id, card_id)
);

-- Tap log (matches RFIDTransactionRepository insert columns)
CREATE TABLE public.rfid_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    card_id VARCHAR(20) NOT NULL REFERENCES public.rfid_cards (card_id),
    user_id UUID REFERENCES auth.users (id) ON DELETE SET NULL,
    card_type TEXT,
    tap_type TEXT NOT NULL,
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    gps_timestamp TIMESTAMPTZ,
    location TEXT,
    reader_id TEXT,
    vehicle_id TEXT,
    fare_amount DOUBLE PRECISION,
    fare_status TEXT,
    metadata JSONB
);

CREATE INDEX idx_rfid_cards_card_id ON public.rfid_cards (card_id);
CREATE INDEX idx_user_rfid_cards_user_id ON public.user_rfid_cards (user_id);
CREATE INDEX idx_user_rfid_cards_card_id ON public.user_rfid_cards (card_id);
CREATE INDEX idx_rfid_transactions_card_id ON public.rfid_transactions (card_id);
CREATE INDEX idx_rfid_transactions_user_id ON public.rfid_transactions (user_id);
CREATE INDEX idx_rfid_transactions_timestamp ON public.rfid_transactions (timestamp DESC);

ALTER TABLE public.rfid_cards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_rfid_cards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rfid_transactions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated can read RFID catalog"
    ON public.rfid_cards FOR SELECT
    TO authenticated
    USING (TRUE);

CREATE POLICY "Users can view their own RFID links"
    ON public.user_rfid_cards FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users can link cards to their account"
    ON public.user_rfid_cards FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own RFID links"
    ON public.user_rfid_cards FOR UPDATE
    USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own RFID cards"
    ON public.user_rfid_cards FOR DELETE
    USING (auth.uid() = user_id);

CREATE POLICY "Operators and Admins can view all RFID links"
    ON public.user_rfid_cards FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND (
                  u.user_role = 'Transport Operator'::public.user_role_enum
                  OR u.user_role = 'Admin'::public.user_role_enum
              )
        )
    );

CREATE POLICY "Users can view own tap transactions"
    ON public.rfid_transactions FOR SELECT
    USING (
        auth.uid() IS NOT NULL
        AND user_id IS NOT NULL
        AND auth.uid() = user_id
    );

CREATE POLICY "Operators and Admins can view all tap transactions"
    ON public.rfid_transactions FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND (
                  u.user_role = 'Transport Operator'::public.user_role_enum
                  OR u.user_role = 'Admin'::public.user_role_enum
              )
        )
    );

CREATE POLICY "Authenticated can insert tap transactions"
    ON public.rfid_transactions FOR INSERT
    TO authenticated
    WITH CHECK (TRUE);

-- One physical card → at most one active link row (case-insensitive card_id)
CREATE UNIQUE INDEX user_rfid_cards_one_active_link_per_card
    ON public.user_rfid_cards (LOWER(TRIM(card_id)));

-- -----------------------------------------------------------------------------
-- 9) spending_history (wallet + fare history; includes geofence_name)
-- -----------------------------------------------------------------------------
CREATE TABLE public.spending_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    transaction_type VARCHAR(20) NOT NULL,
    amount NUMERIC(10, 2) NOT NULL,
    description TEXT,
    vehicle_id VARCHAR(50),
    card_id VARCHAR(20),
    geofence_name VARCHAR(255),
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_spending_history_user_id ON public.spending_history (user_id);
CREATE INDEX idx_spending_history_timestamp ON public.spending_history (timestamp DESC);
CREATE INDEX idx_spending_history_type ON public.spending_history (transaction_type);
CREATE INDEX idx_spending_history_card_id ON public.spending_history (card_id);
CREATE INDEX idx_spending_history_geofence_name ON public.spending_history (geofence_name);

ALTER TABLE public.spending_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own spending history"
    ON public.spending_history FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own spending history"
    ON public.spending_history FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Operators can view all spending history"
    ON public.spending_history FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role IN (
                  'Transport Operator'::public.user_role_enum,
                  'Admin'::public.user_role_enum
              )
        )
    );

-- -----------------------------------------------------------------------------
-- 10) geofences
-- -----------------------------------------------------------------------------
CREATE TABLE public.geofences (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    type TEXT NOT NULL,
    shape JSONB NOT NULL,
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ,
    metadata JSONB,
    CONSTRAINT check_geofence_type CHECK (
        type IN (
            'bus_stop',
            'terminal',
            'depot',
            'restricted_area',
            'fare_zone',
            'custom'
        )
    ),
    CONSTRAINT check_shape_type CHECK (
        (
            shape->>'type' = 'circular'
            AND shape ? 'center_latitude'
            AND shape ? 'center_longitude'
            AND shape ? 'radius_meters'
        )
        OR (
            shape->>'type' = 'polygonal'
            AND shape ? 'coordinates'
            AND jsonb_typeof(shape->'coordinates') = 'array'
        )
    )
);

CREATE INDEX idx_geofences_type ON public.geofences (type);
CREATE INDEX idx_geofences_is_active ON public.geofences (is_active);
CREATE INDEX idx_geofences_created_at ON public.geofences (created_at DESC);
CREATE INDEX idx_geofences_shape_gin ON public.geofences USING GIN (shape);

ALTER TABLE public.geofences ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can view active geofences"
    ON public.geofences FOR SELECT
    TO authenticated
    USING (is_active = TRUE);

CREATE POLICY "Admins and Operators can view all geofences"
    ON public.geofences FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role IN (
                  'Admin'::public.user_role_enum,
                  'Transport Operator'::public.user_role_enum
              )
        )
    );

CREATE POLICY "Admins can insert geofences"
    ON public.geofences FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE POLICY "Admins can update geofences"
    ON public.geofences FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE POLICY "Admins can delete geofences"
    ON public.geofences FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE OR REPLACE FUNCTION public.update_geofences_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER trigger_update_geofences_updated_at
    BEFORE UPDATE ON public.geofences
    FOR EACH ROW
    EXECUTE FUNCTION public.update_geofences_updated_at();

-- -----------------------------------------------------------------------------
-- 11) fare_matrix
-- -----------------------------------------------------------------------------
CREATE TABLE public.fare_matrix (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    base_fare NUMERIC(10, 2) NOT NULL CHECK (base_fare > 0),
    rate_per_km NUMERIC(10, 2) NOT NULL CHECK (rate_per_km >= 0),
    implementation_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    is_active BOOLEAN NOT NULL DEFAULT FALSE,
    created_by UUID REFERENCES auth.users (id) ON DELETE SET NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_fare_matrix_is_active ON public.fare_matrix (is_active);
CREATE INDEX idx_fare_matrix_implementation_date ON public.fare_matrix (implementation_date DESC);

CREATE UNIQUE INDEX idx_fare_matrix_single_active ON public.fare_matrix (is_active)
    WHERE is_active = TRUE;

ALTER TABLE public.fare_matrix ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can view active fare matrix"
    ON public.fare_matrix FOR SELECT
    TO authenticated
    USING (is_active = TRUE);

CREATE POLICY "Admins and Operators can view all fare matrices"
    ON public.fare_matrix FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role IN (
                  'Admin'::public.user_role_enum,
                  'Transport Operator'::public.user_role_enum
              )
        )
    );

CREATE POLICY "Admins can insert fare matrices"
    ON public.fare_matrix FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE POLICY "Admins can update fare matrices"
    ON public.fare_matrix FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE POLICY "Admins can delete fare matrices"
    ON public.fare_matrix FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE OR REPLACE FUNCTION public.update_fare_matrix_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER trigger_update_fare_matrix_updated_at
    BEFORE UPDATE ON public.fare_matrix
    FOR EACH ROW
    EXECUTE FUNCTION public.update_fare_matrix_updated_at();

INSERT INTO public.fare_matrix (base_fare, rate_per_km, implementation_date, is_active, description)
SELECT 12.00,
       2.50,
       NOW(),
       TRUE,
       'Default fare matrix — initial seed'
WHERE NOT EXISTS (
    SELECT 1 FROM public.fare_matrix WHERE is_active = TRUE LIMIT 1
);

-- -----------------------------------------------------------------------------
-- 12) Location tracking (SupabaseLocationService)
-- -----------------------------------------------------------------------------
CREATE TABLE public.user_locations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    latitude NUMERIC(10, 8) NOT NULL,
    longitude NUMERIC(11, 8) NOT NULL,
    is_tracking BOOLEAN NOT NULL DEFAULT FALSE,
    last_updated TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (user_id)
);

CREATE TABLE public.location_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    latitude NUMERIC(10, 8) NOT NULL,
    longitude NUMERIC(11, 8) NOT NULL,
    timestamp TIMESTAMPTZ DEFAULT NOW(),
    accuracy NUMERIC(8, 2),
    speed NUMERIC(8, 2),
    heading NUMERIC(8, 2)
);

CREATE INDEX idx_user_locations_user_id ON public.user_locations (user_id);
CREATE INDEX idx_user_locations_tracking ON public.user_locations (is_tracking);
CREATE INDEX idx_location_history_user_id ON public.location_history (user_id);
CREATE INDEX idx_location_history_timestamp ON public.location_history (timestamp DESC);

ALTER TABLE public.user_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.location_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view all locations"
    ON public.user_locations FOR SELECT
    TO authenticated
    USING (TRUE);

CREATE POLICY "Users can update their own location"
    ON public.user_locations FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own location"
    ON public.user_locations FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can view all location history"
    ON public.location_history FOR SELECT
    TO authenticated
    USING (TRUE);

CREATE POLICY "Users can insert their own location history"
    ON public.location_history FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER update_user_locations_updated_at
    BEFORE UPDATE ON public.user_locations
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- 13) daily_assignment_log
-- -----------------------------------------------------------------------------
CREATE TABLE public.daily_assignment_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    driver_name TEXT NOT NULL,
    pao_name TEXT NOT NULL,
    vehicle_number TEXT NOT NULL,
    operator_id UUID REFERENCES public.users (id) ON DELETE SET NULL,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_daily_assignment_log_vehicle_number ON public.daily_assignment_log (vehicle_number);
CREATE INDEX idx_daily_assignment_log_operator_id ON public.daily_assignment_log (operator_id);
CREATE INDEX idx_daily_assignment_log_assigned_at ON public.daily_assignment_log (assigned_at DESC);

ALTER TABLE public.daily_assignment_log ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Transport Operators can insert assignments"
    ON public.daily_assignment_log FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Transport Operator'::public.user_role_enum
        )
    );

CREATE POLICY "Transport Operators can view their assignments"
    ON public.daily_assignment_log FOR SELECT
    TO authenticated
    USING (
        operator_id = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role IN (
                  'Transport Operator'::public.user_role_enum,
                  'Admin'::public.user_role_enum
              )
        )
    );

CREATE POLICY "Admins can view all assignments"
    ON public.daily_assignment_log FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE POLICY "Admins can insert assignments"
    ON public.daily_assignment_log FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.users u
            WHERE u.id = auth.uid()
              AND u.user_role = 'Admin'::public.user_role_enum
        )
    );

CREATE OR REPLACE FUNCTION public.update_daily_assignment_log_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER trigger_update_daily_assignment_log_updated_at
    BEFORE UPDATE ON public.daily_assignment_log
    FOR EACH ROW
    EXECUTE FUNCTION public.update_daily_assignment_log_updated_at();

-- -----------------------------------------------------------------------------
-- 14) Optional sample geofences (remove or comment out if undesired)
-- -----------------------------------------------------------------------------
INSERT INTO public.geofences (id, name, type, shape, description, is_active)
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
    'Sample bus stop',
    TRUE
) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.geofences (id, name, type, shape, description, is_active)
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
    'Sample terminal polygon',
    TRUE
) ON CONFLICT (id) DO NOTHING;

-- -----------------------------------------------------------------------------
-- Done
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    RAISE NOTICE 'Go Fare schema import finished. Register a test user, then seed rfid_cards as needed.';
END $$;

-- Optional: seed RFID catalog (uncomment). Card IDs must exist before passengers link them.
-- INSERT INTO public.rfid_cards (card_id, card_type) VALUES
-- ('GFID001234567890', 'RFID'),
-- ('17F29A66', 'RFID');
