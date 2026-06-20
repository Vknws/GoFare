-- RFID Card Integration Database Schema for Go Fare Application

-- Table for storing RFID card information
CREATE TABLE rfid_cards (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  card_id VARCHAR(20) UNIQUE NOT NULL,
  card_type VARCHAR(50) DEFAULT 'RFID',
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

-- Table for linking RFID cards to users
CREATE TABLE user_rfid_cards (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  card_id VARCHAR(20) REFERENCES rfid_cards(card_id) ON DELETE CASCADE,
  linked_at TIMESTAMP DEFAULT NOW(),
  is_active BOOLEAN DEFAULT true,
  last_used_at TIMESTAMP,
  UNIQUE(user_id, card_id)
);

-- Table for RFID card transactions
CREATE TABLE rfid_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  card_id VARCHAR(20) REFERENCES rfid_cards(card_id),
  user_id UUID REFERENCES auth.users(id),
  transaction_type VARCHAR(20) NOT NULL, -- 'tap_in', 'tap_out', 'payment'
  amount DECIMAL(10,2),
  location VARCHAR(255),
  vehicle_id VARCHAR(50),
  created_at TIMESTAMP DEFAULT NOW()
);

-- Indexes for better performance
CREATE INDEX idx_rfid_cards_card_id ON rfid_cards(card_id);
CREATE INDEX idx_user_rfid_cards_user_id ON user_rfid_cards(user_id);
CREATE INDEX idx_user_rfid_cards_card_id ON user_rfid_cards(card_id);
CREATE INDEX idx_rfid_transactions_card_id ON rfid_transactions(card_id);
CREATE INDEX idx_rfid_transactions_user_id ON rfid_transactions(user_id);
CREATE INDEX idx_rfid_transactions_created_at ON rfid_transactions(created_at);

-- Row Level Security (RLS) policies
ALTER TABLE rfid_cards ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_rfid_cards ENABLE ROW LEVEL SECURITY;
ALTER TABLE rfid_transactions ENABLE ROW LEVEL SECURITY;

-- Policy: Users can only see their own RFID cards
CREATE POLICY "Users can view their own RFID cards" ON user_rfid_cards
  FOR SELECT USING (auth.uid() = user_id);

-- Policy: Users can only link cards to their own account
CREATE POLICY "Users can link cards to their account" ON user_rfid_cards
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Policy: Users can only unlink their own cards
CREATE POLICY "Users can unlink their own cards" ON user_rfid_cards
  FOR UPDATE USING (auth.uid() = user_id);

-- Policy: Users can only see their own transactions
CREATE POLICY "Users can view their own transactions" ON rfid_transactions
  FOR SELECT USING (auth.uid() = user_id);

-- Insert sample RFID cards for testing
INSERT INTO rfid_cards (card_id, card_type) VALUES
('GFID001234567890', 'RFID'),
('GFID987654321098', 'RFID'),
('GFID111122223333', 'RFID'),
('GFID555566667777', 'RFID'),
('GFID999988887777', 'RFID'),
('GFID000011112222', 'RFID'),
-- Real RFID cards for testing
('17F29A66', 'RFID'),
('B9D98589', 'RFID'),
('C3FC7BE4', 'RFID');

-- Function to get user's RFID cards
CREATE OR REPLACE FUNCTION get_user_rfid_cards(user_uuid UUID)
RETURNS TABLE(card_id VARCHAR(20), linked_at TIMESTAMP, last_used_at TIMESTAMP)
LANGUAGE SQL
SECURITY DEFINER
AS $$
  SELECT urc.card_id, urc.linked_at, urc.last_used_at
  FROM user_rfid_cards urc
  WHERE urc.user_id = user_uuid AND urc.is_active = true;
$$;

-- Function to link RFID card to user
CREATE OR REPLACE FUNCTION link_rfid_card_to_user(
  card_id_param VARCHAR(20),
  user_uuid UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Check if card exists
  IF NOT EXISTS (SELECT 1 FROM rfid_cards WHERE card_id = card_id_param AND is_active = true) THEN
    RAISE EXCEPTION 'RFID card not found or inactive';
  END IF;
  
  -- Check if card is already linked
  IF EXISTS (SELECT 1 FROM user_rfid_cards WHERE card_id = card_id_param AND is_active = true) THEN
    RAISE EXCEPTION 'RFID card is already linked to another user';
  END IF;
  
  -- Link the card
  INSERT INTO user_rfid_cards (user_id, card_id)
  VALUES (user_uuid, card_id_param);
  
  RETURN TRUE;
END;
$$;

-- Function to unlink RFID card from user
CREATE OR REPLACE FUNCTION unlink_rfid_card_from_user(card_id_param VARCHAR(20))
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE user_rfid_cards 
  SET is_active = false 
  WHERE card_id = card_id_param AND is_active = true;
  
  RETURN TRUE;
END;
$$;

-- Function to record RFID transaction
CREATE OR REPLACE FUNCTION record_rfid_transaction(
  card_id_param VARCHAR(20),
  user_uuid UUID,
  transaction_type_param VARCHAR(20),
  amount_param DECIMAL(10,2) DEFAULT NULL,
  location_param VARCHAR(255) DEFAULT NULL,
  vehicle_id_param VARCHAR(50) DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  transaction_id UUID;
BEGIN
  INSERT INTO rfid_transactions (
    card_id, user_id, transaction_type, amount, location, vehicle_id
  ) VALUES (
    card_id_param, user_uuid, transaction_type_param, amount_param, location_param, vehicle_id_param
  ) RETURNING id INTO transaction_id;
  
  -- Update last_used_at for the card
  UPDATE user_rfid_cards 
  SET last_used_at = NOW() 
  WHERE card_id = card_id_param AND user_id = user_uuid;
  
  RETURN transaction_id;
END;
$$;
