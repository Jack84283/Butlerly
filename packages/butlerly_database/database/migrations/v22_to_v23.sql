-- Repair version-22 installations created while statement rows were
-- independent of transactions. Later version-22 builds retained this logical
-- reference, so ButlerlyDatabase skips this statement when the column already
-- exists.
ALTER TABLE statement_rows ADD COLUMN transaction_id TEXT;
