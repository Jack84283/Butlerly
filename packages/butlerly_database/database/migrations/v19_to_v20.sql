ALTER TABLE payment_settlements ADD COLUMN funding_payment_source_id
  TEXT REFERENCES payment_sources(id) ON DELETE SET NULL;
