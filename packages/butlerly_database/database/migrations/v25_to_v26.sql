ALTER TABLE merchant_normalization_patterns ADD COLUMN pattern_kind TEXT NOT NULL DEFAULT 'substring' CHECK(pattern_kind IN ('substring', 'regex'));
ALTER TABLE merchant_normalization_patterns ADD COLUMN payment_source_id TEXT REFERENCES payment_sources(id) CHECK(pattern_kind = 'regex' OR payment_source_id IS NULL);
ALTER TABLE merchant_normalization_patterns ADD COLUMN provenance TEXT NOT NULL DEFAULT 'unknown' CHECK(provenance IN ('unknown', 'userConfirmed', 'manual', 'inferred'));
