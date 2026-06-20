-- ============================================================
-- Optimize Spending History Queries for Better Performance
-- ============================================================
-- This adds composite indexes for common query patterns
-- ============================================================

-- Composite index for user_id + timestamp (most common query pattern)
-- This significantly speeds up queries that filter by user and order by timestamp
CREATE INDEX IF NOT EXISTS idx_spending_history_user_timestamp 
ON public.spending_history(user_id, timestamp DESC);

-- Composite index for card_id + timestamp (for card-based queries)
CREATE INDEX IF NOT EXISTS idx_spending_history_card_timestamp 
ON public.spending_history(card_id, timestamp DESC);

-- Composite index for transaction_type + timestamp (for operator queries)
CREATE INDEX IF NOT EXISTS idx_spending_history_type_timestamp 
ON public.spending_history(transaction_type, timestamp DESC);

-- Verify indexes were created
SELECT 
    indexname,
    indexdef
FROM pg_indexes
WHERE tablename = 'spending_history'
ORDER BY indexname;

