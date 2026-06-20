-- Migration: Add tables for physical Go Fare card linking feature
-- Run this in Supabase SQL Editor after the passenger_type migration

-- Step 1: Create physical_cards table (for all physical cards in the system)
CREATE TABLE IF NOT EXISTS physical_cards (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    card_number TEXT UNIQUE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    issued_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

-- Add index for faster card number lookups
CREATE INDEX IF NOT EXISTS idx_physical_cards_card_number ON physical_cards(card_number);

-- Step 2: Create linked_cards table (linking physical cards to users)
CREATE TABLE IF NOT EXISTS linked_cards (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    card_number TEXT NOT NULL REFERENCES physical_cards(card_number) ON DELETE CASCADE,
    card_nickname TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    is_primary BOOLEAN NOT NULL DEFAULT false,
    linked_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    last_used_at TIMESTAMP WITH TIME ZONE,
    UNIQUE(user_id, card_number)
);

-- Add indexes for better query performance
CREATE INDEX IF NOT EXISTS idx_linked_cards_user_id ON linked_cards(user_id);
CREATE INDEX IF NOT EXISTS idx_linked_cards_card_number ON linked_cards(card_number);

-- Step 3: Add constraint to ensure only one primary card per user
CREATE OR REPLACE FUNCTION ensure_one_primary_card()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.is_primary = true THEN
        UPDATE linked_cards 
        SET is_primary = false 
        WHERE user_id = NEW.user_id AND id != NEW.id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_ensure_one_primary_card
    BEFORE INSERT OR UPDATE ON linked_cards
    FOR EACH ROW
    EXECUTE FUNCTION ensure_one_primary_card();

-- Step 4: Add RLS (Row Level Security) policies
ALTER TABLE physical_cards ENABLE ROW LEVEL SECURITY;
ALTER TABLE linked_cards ENABLE ROW LEVEL SECURITY;

-- Policy: Users can view their own linked cards
CREATE POLICY "Users can view their own linked cards"
    ON linked_cards FOR SELECT
    USING (auth.uid() = user_id);

-- Policy: Users can insert their own linked cards
CREATE POLICY "Users can insert their own linked cards"
    ON linked_cards FOR INSERT
    WITH CHECK (auth.uid() = user_id);

-- Policy: Users can update their own linked cards
CREATE POLICY "Users can update their own linked cards"
    ON linked_cards FOR UPDATE
    USING (auth.uid() = user_id);

-- Policy: Users can delete their own linked cards
CREATE POLICY "Users can delete their own linked cards"
    ON linked_cards FOR DELETE
    USING (auth.uid() = user_id);

-- Policy: Users can view physical cards (for verification during linking)
CREATE POLICY "Users can view physical cards"
    ON physical_cards FOR SELECT
    TO authenticated
    USING (true);

-- Step 5: Insert some sample physical cards for testing (optional)
-- Uncomment the lines below if you want sample data

-- INSERT INTO physical_cards (card_number, is_active) VALUES
--     ('1234567890123456', true),
--     ('2345678901234567', true),
--     ('3456789012345678', true),
--     ('4567890123456789', true),
--     ('5678901234567890', true);

-- Step 6: Create a function to automatically set first card as primary
CREATE OR REPLACE FUNCTION set_first_card_as_primary()
RETURNS TRIGGER AS $$
DECLARE
    card_count INTEGER;
BEGIN
    -- Count existing cards for this user
    SELECT COUNT(*) INTO card_count
    FROM linked_cards
    WHERE user_id = NEW.user_id;
    
    -- If this is the first card, make it primary
    IF card_count = 0 THEN
        NEW.is_primary := true;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_set_first_card_as_primary
    BEFORE INSERT ON linked_cards
    FOR EACH ROW
    EXECUTE FUNCTION set_first_card_as_primary();

-- Verification queries (optional - uncomment to run)
-- SELECT * FROM physical_cards;
-- SELECT * FROM linked_cards;
-- SELECT column_name, data_type FROM information_schema.columns WHERE table_name = 'linked_cards';

