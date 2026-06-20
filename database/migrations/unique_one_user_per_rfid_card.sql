-- Enforce: each RFID card_id can be linked to at most ONE user at a time.
-- Any user may still link MANY different cards to their account (many rows per user_id).
-- The legacy UNIQUE(user_id, card_id) only prevents duplicate rows for the same user;
-- it does NOT stop two different users from linking the same card_id — this index fixes that.
--
-- Run in Supabase SQL Editor after backing up user_rfid_cards.

-- 1) Remove duplicate card assignments (same card, different users or duplicate rows).
--    Keeps the row with the smallest id (oldest UUID) per case-insensitive card_id.
DELETE FROM public.user_rfid_cards u
WHERE u.id NOT IN (
  SELECT DISTINCT ON (LOWER(TRIM(u2.card_id))) u2.id
  FROM public.user_rfid_cards u2
  ORDER BY
    LOWER(TRIM(u2.card_id)),
    COALESCE(u2.linked_at, '-infinity'::timestamptz),
    u2.id
);

-- 2) One link row per physical card (case-insensitive match with app normalization).
CREATE UNIQUE INDEX IF NOT EXISTS user_rfid_cards_one_active_link_per_card
  ON public.user_rfid_cards (LOWER(TRIM(card_id)));

COMMENT ON INDEX public.user_rfid_cards_one_active_link_per_card IS
  'One card_id → one user only; each user may still have many card_ids.';
