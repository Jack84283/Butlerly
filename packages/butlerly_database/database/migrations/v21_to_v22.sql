-- Remove only the transaction foreign key; retain the logical reference.
CREATE TABLE statement_rows_v22 (
      id TEXT PRIMARY KEY NOT NULL,
      statement_id TEXT NOT NULL REFERENCES financial_statements(id) ON DELETE CASCADE,
      position INTEGER NOT NULL CHECK(position >= 0),
      original_text TEXT NOT NULL,
      transaction_date TEXT,
      posting_date TEXT,
      description TEXT,
      merchant_descriptor TEXT,
      amount TEXT,
      currency TEXT,
      direction TEXT,
      row_kind TEXT NOT NULL,
      confidence REAL CHECK(confidence IS NULL OR (confidence >= 0 AND confidence <= 1)),
      source_context TEXT,
      status TEXT NOT NULL,
      transaction_id TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      merchant_id TEXT REFERENCES merchants(id),
      category_id TEXT REFERENCES categories(id),
      tag_ids TEXT,
      payment_source_id TEXT REFERENCES payment_sources(id),
      source_reference_id TEXT,
      review_reason TEXT,
      disposition_reason TEXT,
      status_before_skip TEXT,
      subcategory_id TEXT REFERENCES categories(id),
      UNIQUE(statement_id, position)
    );
INSERT INTO statement_rows_v22 (
  id, statement_id, position, original_text, transaction_date, posting_date, description, merchant_descriptor, amount, currency, direction, row_kind, confidence, source_context, status, transaction_id, created_at, updated_at, merchant_id, category_id, tag_ids, payment_source_id, source_reference_id, review_reason, disposition_reason, status_before_skip, subcategory_id
)
SELECT id, statement_id, position, original_text, transaction_date, posting_date, description, merchant_descriptor, amount, currency, direction, row_kind, confidence, source_context, status, transaction_id, created_at, updated_at, merchant_id, category_id, tag_ids, payment_source_id, source_reference_id, review_reason, disposition_reason, status_before_skip, subcategory_id FROM statement_rows;
DROP TABLE statement_rows;
ALTER TABLE statement_rows_v22 RENAME TO statement_rows;
CREATE INDEX idx_statement_rows_status ON statement_rows(statement_id, status);
