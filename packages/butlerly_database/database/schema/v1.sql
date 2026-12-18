PRAGMA foreign_keys = ON;

CREATE TABLE analysis_findings (
      id TEXT PRIMARY KEY NOT NULL,
      rule_id TEXT NOT NULL,
      rule_version TEXT NOT NULL,
      definition_hash TEXT NOT NULL,
      period_start TEXT NOT NULL,
      period_end TEXT NOT NULL,
      time_zone_id TEXT NOT NULL,
      payload TEXT NOT NULL,
      lifecycle TEXT NOT NULL,
      generated_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE analysis_rule_activations (
      rule_id TEXT PRIMARY KEY NOT NULL,
      active_rule_version TEXT NOT NULL,
      enabled INTEGER NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE analysis_rule_configurations (
      rule_id TEXT PRIMARY KEY NOT NULL,
      configuration TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE analysis_rule_definitions (
      rule_id TEXT NOT NULL,
      rule_version TEXT NOT NULL,
      schema_version TEXT NOT NULL,
      source_type TEXT NOT NULL,
      definition TEXT NOT NULL,
      canonical_definition TEXT NOT NULL,
      definition_hash TEXT NOT NULL,
      validation_status TEXT NOT NULL,
      validation_diagnostics TEXT,
      installed_at TEXT NOT NULL,
      retired_at TEXT,
      PRIMARY KEY(rule_id, rule_version)
    );

CREATE TABLE analysis_rule_results (
      id TEXT PRIMARY KEY NOT NULL,
      rule_id TEXT NOT NULL,
      rule_version TEXT NOT NULL,
      definition_hash TEXT NOT NULL,
      result_type TEXT NOT NULL,
      surface TEXT NOT NULL,
      period_start TEXT NOT NULL,
      period_end TEXT NOT NULL,
      period_type TEXT NOT NULL DEFAULT 'selected_period',
      time_zone_id TEXT NOT NULL,
      dataset_mode TEXT NOT NULL,
      currency_basis TEXT NOT NULL,
      base_currency TEXT,
      dimension TEXT,
      result_set_key TEXT,
      result_set_size INTEGER NOT NULL DEFAULT 1,
      payload TEXT NOT NULL,
      calculated_at TEXT NOT NULL,
      source_revision INTEGER NOT NULL,
      freshness TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK (freshness IN ('fresh', 'stale'))
    );

CREATE TABLE attachment_links (
      id TEXT PRIMARY KEY NOT NULL,
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      evidence_id TEXT NOT NULL REFERENCES evidence_items(id),
      created_at TEXT NOT NULL,
      UNIQUE(transaction_id, evidence_id)
    );

CREATE TABLE categories (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      origin TEXT NOT NULL,
      parent_id TEXT REFERENCES categories(id),
      status TEXT NOT NULL DEFAULT 'active',
      created_at TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT ''
    );

CREATE TABLE category_translations (
      category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
      locale TEXT NOT NULL,
      label TEXT NOT NULL,
      PRIMARY KEY(category_id, locale)
    );

CREATE TABLE duplicate_candidate_group_transactions (
      group_id TEXT NOT NULL REFERENCES duplicate_candidate_groups(id) ON DELETE CASCADE,
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      PRIMARY KEY(group_id, transaction_id)
    );

CREATE TABLE duplicate_candidate_groups (
      id TEXT PRIMARY KEY NOT NULL,
      transaction_date TEXT NOT NULL,
      amount_coefficient TEXT NOT NULL,
      amount_scale INTEGER NOT NULL CHECK(amount_scale >= 0),
      currency TEXT NOT NULL,
      direction TEXT NOT NULL,
      status TEXT NOT NULL,
      selected_transaction_id TEXT REFERENCES transactions(id),
      statement_rows TEXT NOT NULL DEFAULT '[]',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE recurring_pattern_decisions (
      id TEXT PRIMARY KEY NOT NULL,
      pattern_key TEXT NOT NULL UNIQUE,
      status TEXT NOT NULL CHECK(status IN ('confirmed', 'rejected', 'corrected')),
      cadence TEXT NOT NULL CHECK(cadence IN ('weekly', 'biweekly', 'monthly', 'quarterly', 'irregular')),
      interval_days INTEGER NOT NULL CHECK(interval_days > 0),
      expected_amount_coefficient TEXT NOT NULL,
      expected_amount_scale INTEGER NOT NULL CHECK(expected_amount_scale >= 0),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE evidence_items (
      id TEXT PRIMARY KEY NOT NULL,
      type TEXT NOT NULL,
      original_name TEXT NOT NULL,
      media_type TEXT NOT NULL,
      provenance_id TEXT NOT NULL REFERENCES provenances(id),
      created_at TEXT NOT NULL,
      source_language TEXT,
      local_file_name TEXT
    );

CREATE TABLE entity_tombstones (
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      deleted_at TEXT NOT NULL,
      PRIMARY KEY(entity_type, entity_id)
    );

CREATE TABLE exchange_rates (
      id TEXT PRIMARY KEY NOT NULL,
      from_currency TEXT NOT NULL,
      to_currency TEXT NOT NULL,
      rate_coefficient TEXT NOT NULL,
      rate_scale INTEGER NOT NULL CHECK(rate_scale >= 0),
      effective_at TEXT NOT NULL,
      source TEXT NOT NULL
    );

CREATE TABLE extractions (
      id TEXT PRIMARY KEY NOT NULL,
      evidence_id TEXT NOT NULL REFERENCES evidence_items(id) ON DELETE CASCADE,
      values_json TEXT NOT NULL,
      provenance_id TEXT NOT NULL REFERENCES provenances(id),
      created_at TEXT NOT NULL
    );

CREATE TABLE financial_statements (
      id TEXT PRIMARY KEY NOT NULL,
      evidence_id TEXT NOT NULL UNIQUE REFERENCES evidence_items(id) ON DELETE CASCADE,
      payment_source_id TEXT REFERENCES payment_sources(id),
      status TEXT NOT NULL,
      institution TEXT,
      masked_account_identifier TEXT,
      period_start TEXT,
      period_end TEXT,
      extraction_message TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      statement_date TEXT,
      currency TEXT,
      opening_balance TEXT,
      closing_balance TEXT,
      original_filename TEXT,
      raw_text_reference TEXT,
      CHECK ((period_start IS NULL) = (period_end IS NULL))
    );

CREATE TABLE merchants (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active',
      raw_name TEXT,
      normalized_name TEXT NOT NULL DEFAULT '',
      default_category_id TEXT REFERENCES categories(id),
      default_subcategory_id TEXT REFERENCES categories(id),
      is_built_in INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT ''
    );

CREATE TABLE merchant_aliases (
      id TEXT PRIMARY KEY NOT NULL,
      merchant_id TEXT NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
      alias TEXT NOT NULL,
      normalized_alias TEXT NOT NULL,
      payment_source_id TEXT REFERENCES payment_sources(id),
      provenance TEXT NOT NULL DEFAULT 'unknown' CHECK(provenance IN ('unknown', 'userConfirmed', 'manual', 'inferred')),
      status TEXT NOT NULL DEFAULT 'active',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

CREATE TABLE merchant_normalization_patterns (
      id TEXT PRIMARY KEY NOT NULL,
      merchant_id TEXT NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
      pattern TEXT NOT NULL,
      normalized_pattern TEXT NOT NULL,
      pattern_kind TEXT NOT NULL DEFAULT 'substring' CHECK(pattern_kind IN ('substring', 'regex')),
      payment_source_id TEXT REFERENCES payment_sources(id) CHECK(pattern_kind = 'regex' OR payment_source_id IS NULL),
      provenance TEXT NOT NULL DEFAULT 'unknown' CHECK(provenance IN ('unknown', 'userConfirmed', 'manual', 'inferred')),
      status TEXT NOT NULL DEFAULT 'active',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE(merchant_id, normalized_pattern)
    );

CREATE TABLE normalized_money (
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      exchange_rate_id TEXT REFERENCES exchange_rates(id),
      amount_coefficient TEXT NOT NULL,
      amount_scale INTEGER NOT NULL CHECK(amount_scale >= 0),
      currency TEXT NOT NULL,
      normalization_source TEXT NOT NULL DEFAULT 'exchangeRate',
      base_currency TEXT NOT NULL,
      effective_date TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY(transaction_id, exchange_rate_id)
    );

CREATE TABLE payment_sources (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      status TEXT NOT NULL,
      display_identity TEXT,
      last_four TEXT,
      issuer TEXT,
      network TEXT,
      currency TEXT,
      note TEXT,
      created_at TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT ''
    );

CREATE TABLE provenances (
      id TEXT PRIMARY KEY NOT NULL,
      source_type TEXT NOT NULL,
      captured_at TEXT NOT NULL,
      source_id TEXT,
      original_representation TEXT,
      source_language TEXT
    );

CREATE TABLE reconciliation_candidates (
      id TEXT PRIMARY KEY NOT NULL,
      receipt_transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      payment_transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      score REAL NOT NULL CHECK(score >= 0 AND score <= 1),
      reasons_json TEXT NOT NULL,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE(receipt_transaction_id, payment_transaction_id)
    );

CREATE TABLE reconciliation_links (
      id TEXT PRIMARY KEY NOT NULL,
      candidate_id TEXT NOT NULL UNIQUE REFERENCES reconciliation_candidates(id),
      receipt_transaction_id TEXT NOT NULL REFERENCES transactions(id),
      payment_transaction_id TEXT NOT NULL REFERENCES transactions(id),
      created_at TEXT NOT NULL,
      UNIQUE(receipt_transaction_id, payment_transaction_id)
    );

CREATE TABLE reference_data (
      id TEXT PRIMARY KEY NOT NULL,
      code TEXT NOT NULL,
      type TEXT NOT NULL,
      origin TEXT NOT NULL,
      status TEXT NOT NULL
    );

CREATE TABLE reference_data_translations (
      reference_data_id TEXT NOT NULL REFERENCES reference_data(id) ON DELETE CASCADE,
      locale TEXT NOT NULL,
      label TEXT NOT NULL,
      PRIMARY KEY(reference_data_id, locale)
    );

CREATE TABLE restore_commits (
      operation_id TEXT PRIMARY KEY NOT NULL,
      committed_at TEXT NOT NULL
    );

CREATE TABLE restore_context (
      id INTEGER PRIMARY KEY NOT NULL CHECK(id = 1),
      backup_time TEXT NOT NULL
    );

CREATE TABLE review_issues (
      id TEXT PRIMARY KEY NOT NULL,
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      reason TEXT NOT NULL,
      status TEXT NOT NULL,
      detail TEXT,
      created_at TEXT NOT NULL,
      closed_at TEXT
    );

CREATE TABLE statement_rows (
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

CREATE TABLE suggestions (
      id TEXT PRIMARY KEY NOT NULL,
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      target TEXT NOT NULL,
      proposed_value TEXT NOT NULL,
      method TEXT NOT NULL,
      status TEXT NOT NULL,
      provenance_id TEXT NOT NULL REFERENCES provenances(id),
      created_at TEXT NOT NULL,
      decided_at TEXT,
      confidence REAL CHECK(confidence IS NULL OR (confidence >= 0 AND confidence <= 1)),
      rationale TEXT,
      provider TEXT,
      model TEXT
    );

CREATE TABLE tag_translations (
      tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
      locale TEXT NOT NULL,
      label TEXT NOT NULL,
      PRIMARY KEY(tag_id, locale)
    );

CREATE TABLE tags (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active',
      created_at TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT ''
    );

CREATE TABLE transaction_rules (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      description TEXT,
      enabled INTEGER NOT NULL DEFAULT 1,
      priority INTEGER NOT NULL DEFAULT 0,
      merchant_id TEXT,
      category_id TEXT,
      payment_source_id TEXT,
      tag_id TEXT,
      description_contains TEXT,
      raw_counterparty_contains TEXT,
      assign_merchant_id TEXT,
      assign_category_id TEXT,
      assign_subcategory_id TEXT,
      assign_payment_source_id TEXT,
      assign_tag_id TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK (
        merchant_id IS NOT NULL OR category_id IS NOT NULL OR
        payment_source_id IS NOT NULL OR tag_id IS NOT NULL OR
        description_contains IS NOT NULL OR raw_counterparty_contains IS NOT NULL
      ),
      CHECK (
        assign_merchant_id IS NOT NULL OR assign_category_id IS NOT NULL OR
        assign_subcategory_id IS NOT NULL OR assign_payment_source_id IS NOT NULL OR
        assign_tag_id IS NOT NULL
      )
    );

CREATE INDEX idx_merchant_aliases_merchant
  ON merchant_aliases(merchant_id, status);

CREATE INDEX idx_merchant_patterns_merchant
  ON merchant_normalization_patterns(merchant_id, status);

CREATE INDEX idx_transaction_rules_priority
  ON transaction_rules(enabled, priority);

CREATE TRIGGER merchant_aliases_tombstone AFTER DELETE ON merchant_aliases
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('merchant_aliases', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;

CREATE TRIGGER merchant_aliases_tombstone_clear AFTER INSERT ON merchant_aliases
BEGIN
  DELETE FROM entity_tombstones
  WHERE entity_type = 'merchant_aliases' AND entity_id = NEW.id;
END;

CREATE TRIGGER merchant_normalization_patterns_tombstone
AFTER DELETE ON merchant_normalization_patterns
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES(
    'merchant_normalization_patterns',
    OLD.id,
    strftime('%Y-%m-%dT%H:%M:%fZ','now')
  )
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;

CREATE TRIGGER merchant_normalization_patterns_tombstone_clear
AFTER INSERT ON merchant_normalization_patterns
BEGIN
  DELETE FROM entity_tombstones
  WHERE entity_type = 'merchant_normalization_patterns' AND entity_id = NEW.id;
END;

CREATE TRIGGER transaction_rules_tombstone AFTER DELETE ON transaction_rules
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('transaction_rules', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;

CREATE TRIGGER transaction_rules_tombstone_clear AFTER INSERT ON transaction_rules
BEGIN
  DELETE FROM entity_tombstones
  WHERE entity_type = 'transaction_rules' AND entity_id = NEW.id;
END;

CREATE TABLE transaction_provenances (
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      provenance_id TEXT NOT NULL REFERENCES provenances(id),
      PRIMARY KEY(transaction_id, provenance_id)
    );

CREATE TABLE transaction_tags (
      transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
      tag_id TEXT NOT NULL REFERENCES tags(id),
      created_at TEXT NOT NULL DEFAULT '',
      PRIMARY KEY(transaction_id, tag_id)
    );

CREATE TABLE transactions (
      id TEXT PRIMARY KEY NOT NULL,
      occurred_at TEXT,
      unknown_time_reason TEXT,
      amount_coefficient TEXT NOT NULL,
      amount_scale INTEGER NOT NULL CHECK(amount_scale >= 0),
      currency TEXT NOT NULL,
      direction TEXT NOT NULL,
      source_type TEXT NOT NULL,
      status TEXT NOT NULL,
      description TEXT,
      raw_counterparty TEXT,
      source_language TEXT,
      notes TEXT,
      payment_source_id TEXT REFERENCES payment_sources(id),
      merchant_id TEXT REFERENCES merchants(id),
      category_id TEXT REFERENCES categories(id),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      transaction_date TEXT,
      occurred_at_utc TEXT,
      time_zone_id TEXT,
      external_reference TEXT,
      subcategory_id TEXT REFERENCES categories(id),
      normalized_description TEXT NOT NULL DEFAULT '',
      CHECK ((occurred_at IS NOT NULL) != (unknown_time_reason IS NOT NULL))
    );

-- User-approved monthly budget limits. Scope IDs refer to master data.
CREATE TABLE IF NOT EXISTS budgets (
      id TEXT PRIMARY KEY NOT NULL,
      scope TEXT NOT NULL CHECK(scope IN ('overall', 'category', 'subcategory', 'merchant')),
      scope_id TEXT,
      currency TEXT NOT NULL,
      amount TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK ((scope = 'overall' AND scope_id IS NULL)
          OR (scope != 'overall' AND scope_id IS NOT NULL)),
      UNIQUE (scope, scope_id, currency)
    );
CREATE UNIQUE INDEX IF NOT EXISTS idx_budget_scope_currency
  ON budgets(scope, COALESCE(scope_id, ''), currency);

CREATE TABLE user_preferences (
      id INTEGER PRIMARY KEY NOT NULL CHECK(id = 1),
      locale TEXT NOT NULL,
      base_currency TEXT NOT NULL,
      time_zone_id TEXT NOT NULL,
      external_ai_enabled INTEGER NOT NULL CHECK(external_ai_enabled IN (0, 1)),
      transaction_save_sound_enabled INTEGER NOT NULL DEFAULT 1 CHECK(transaction_save_sound_enabled IN (0, 1)),
      first_use_completed INTEGER NOT NULL DEFAULT 0 CHECK(first_use_completed IN (0, 1)),
      formatting_locale TEXT,
      region_code TEXT,
      appearance TEXT NOT NULL DEFAULT 'system',
      color_theme TEXT NOT NULL DEFAULT 'butlerRed',
      display_name TEXT NOT NULL DEFAULT '',
      updated_at TEXT NOT NULL DEFAULT ''
    );

CREATE TABLE financial_profiles (
      profile_id TEXT PRIMARY KEY NOT NULL,
      schema_version INTEGER NOT NULL CHECK(schema_version >= 1),
      survey_version TEXT NOT NULL,
      household_size TEXT,
      dependents_count TEXT,
      housing_situation TEXT,
      primary_spending_categories TEXT NOT NULL DEFAULT '[]',
      expense_predictability TEXT,
      categories_to_improve TEXT NOT NULL DEFAULT '[]',
      primary_financial_goal TEXT,
      has_monthly_savings_target INTEGER CHECK(has_monthly_savings_target IN (0, 1)),
      monthly_savings_target TEXT,
      monthly_savings_target_currency TEXT,
      goal_timeframe TEXT,
      budgeting_preference TEXT,
      preferred_insight_types TEXT NOT NULL DEFAULT '[]',
      survey_status TEXT NOT NULL CHECK(survey_status IN ('notStarted', 'inProgress', 'completed')),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      completed_at TEXT,
      CHECK (
        (monthly_savings_target IS NULL AND monthly_savings_target_currency IS NULL)
        OR (monthly_savings_target IS NOT NULL AND monthly_savings_target_currency IS NOT NULL)
      )
    );

CREATE INDEX idx_analysis_findings_lifecycle ON analysis_findings(lifecycle);
CREATE INDEX idx_analysis_findings_rule ON analysis_findings(rule_id, rule_version);
CREATE INDEX idx_analysis_rule_results_lookup
  ON analysis_rule_results(rule_id, rule_version, definition_hash,
                           period_start, period_end, time_zone_id,
                           dataset_mode, currency_basis, base_currency,
                           dimension, freshness);
CREATE INDEX idx_attachment_links_transaction ON attachment_links(transaction_id);
CREATE INDEX idx_categories_parent ON categories(parent_id);
CREATE INDEX idx_duplicate_group_transactions_transaction ON duplicate_candidate_group_transactions(transaction_id);
CREATE INDEX idx_duplicate_groups_status ON duplicate_candidate_groups(status);
CREATE INDEX idx_recurring_pattern_decisions_key
  ON recurring_pattern_decisions(pattern_key);
CREATE INDEX idx_entity_tombstones_deleted_at ON entity_tombstones(deleted_at);
CREATE INDEX idx_reconciliation_candidates_status ON reconciliation_candidates(status);
CREATE INDEX idx_reconciliation_links_payment ON reconciliation_links(payment_transaction_id);
CREATE INDEX idx_reconciliation_links_receipt ON reconciliation_links(receipt_transaction_id);
CREATE INDEX idx_reference_data_type ON reference_data(type);
CREATE INDEX idx_review_issues_active ON review_issues(transaction_id, status);
CREATE INDEX idx_statement_rows_status ON statement_rows(statement_id, status);
CREATE INDEX idx_statements_period ON financial_statements(payment_source_id, period_start, period_end);
CREATE INDEX idx_transactions_category ON transactions(category_id);
CREATE INDEX idx_transactions_duplicate_group_lookup ON transactions(transaction_date, amount_coefficient, amount_scale, currency, direction, status);
CREATE INDEX idx_transactions_external_reference ON transactions(external_reference);
CREATE INDEX idx_transactions_merchant ON transactions(merchant_id);
CREATE INDEX idx_transactions_classification_merchant ON transactions(merchant_id, status, category_id, subcategory_id);
CREATE INDEX idx_transactions_classification_description ON transactions(normalized_description, status, category_id, subcategory_id);
CREATE INDEX idx_transactions_occurred_at ON transactions(occurred_at);
CREATE INDEX idx_transactions_transaction_date ON transactions(transaction_date);

CREATE TRIGGER payment_sources_merge_insert AFTER INSERT ON payment_sources
WHEN NEW.created_at = '' OR NEW.updated_at = ''
BEGIN
  UPDATE payment_sources
  SET created_at = CASE WHEN NEW.created_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.created_at END,
      updated_at = CASE WHEN NEW.updated_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.updated_at END
  WHERE id = NEW.id;
END;
CREATE TRIGGER payment_sources_merge_update AFTER UPDATE ON payment_sources
WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE payment_sources SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = NEW.id;
END;

CREATE TRIGGER merchants_merge_insert AFTER INSERT ON merchants
WHEN NEW.created_at = '' OR NEW.updated_at = ''
BEGIN
  UPDATE merchants
  SET created_at = CASE WHEN NEW.created_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.created_at END,
      updated_at = CASE WHEN NEW.updated_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.updated_at END
  WHERE id = NEW.id;
END;
CREATE TRIGGER merchants_merge_update AFTER UPDATE ON merchants
WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE merchants SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = NEW.id;
END;

CREATE TRIGGER categories_merge_insert AFTER INSERT ON categories
WHEN NEW.created_at = '' OR NEW.updated_at = ''
BEGIN
  UPDATE categories
  SET created_at = CASE WHEN NEW.created_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.created_at END,
      updated_at = CASE WHEN NEW.updated_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.updated_at END
  WHERE id = NEW.id;
END;
CREATE TRIGGER categories_merge_update AFTER UPDATE ON categories
WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE categories SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = NEW.id;
END;

CREATE TRIGGER tags_merge_insert AFTER INSERT ON tags
WHEN NEW.created_at = '' OR NEW.updated_at = ''
BEGIN
  UPDATE tags
  SET created_at = CASE WHEN NEW.created_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.created_at END,
      updated_at = CASE WHEN NEW.updated_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.updated_at END
  WHERE id = NEW.id;
END;
CREATE TRIGGER tags_merge_update AFTER UPDATE ON tags
WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE tags SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = NEW.id;
END;

CREATE TRIGGER transaction_tags_merge_insert AFTER INSERT ON transaction_tags
BEGIN
  UPDATE transaction_tags
  SET created_at = CASE WHEN NEW.created_at = '' THEN strftime('%Y-%m-%dT%H:%M:%fZ','now') ELSE NEW.created_at END
  WHERE transaction_id = NEW.transaction_id AND tag_id = NEW.tag_id;
  DELETE FROM entity_tombstones
  WHERE entity_type = 'transaction_tags'
    AND entity_id = NEW.transaction_id || '|' || NEW.tag_id;
END;

CREATE TRIGGER transactions_tombstone AFTER DELETE ON transactions
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('transactions', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER transactions_tombstone_clear AFTER INSERT ON transactions
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'transactions' AND entity_id = NEW.id;
END;

CREATE TRIGGER payment_sources_tombstone AFTER DELETE ON payment_sources
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('payment_sources', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER payment_sources_tombstone_clear AFTER INSERT ON payment_sources
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'payment_sources' AND entity_id = NEW.id;
END;

CREATE TRIGGER merchants_tombstone AFTER DELETE ON merchants
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('merchants', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER merchants_tombstone_clear AFTER INSERT ON merchants
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'merchants' AND entity_id = NEW.id;
END;

CREATE TRIGGER categories_tombstone AFTER DELETE ON categories
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('categories', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER categories_tombstone_clear AFTER INSERT ON categories
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'categories' AND entity_id = NEW.id;
END;

CREATE TRIGGER tags_tombstone AFTER DELETE ON tags
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('tags', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER tags_tombstone_clear AFTER INSERT ON tags
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'tags' AND entity_id = NEW.id;
END;

CREATE TRIGGER transaction_tags_tombstone AFTER DELETE ON transaction_tags
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('transaction_tags', OLD.transaction_id || '|' || OLD.tag_id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;

CREATE TRIGGER evidence_items_tombstone AFTER DELETE ON evidence_items
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('evidence_items', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER evidence_items_tombstone_clear AFTER INSERT ON evidence_items
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'evidence_items' AND entity_id = NEW.id;
END;

CREATE TRIGGER attachment_links_tombstone AFTER DELETE ON attachment_links
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('attachment_links', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER attachment_links_tombstone_clear AFTER INSERT ON attachment_links
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'attachment_links' AND entity_id = NEW.id;
END;

CREATE TRIGGER reconciliation_links_tombstone AFTER DELETE ON reconciliation_links
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('reconciliation_links', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id) DO UPDATE SET deleted_at = excluded.deleted_at;
END;
CREATE TRIGGER reconciliation_links_tombstone_clear AFTER INSERT ON reconciliation_links
BEGIN
  DELETE FROM entity_tombstones WHERE entity_type = 'reconciliation_links' AND entity_id = NEW.id;
END;

CREATE TABLE payment_settlements (
      id TEXT PRIMARY KEY NOT NULL,
      payment_source_id TEXT NOT NULL REFERENCES payment_sources(id),
      funding_payment_source_id TEXT REFERENCES payment_sources(id) ON DELETE SET NULL,
      payment_amount_coefficient TEXT NOT NULL,
      payment_amount_scale INTEGER NOT NULL CHECK(payment_amount_scale >= 0),
      payment_currency TEXT NOT NULL,
      payment_date TEXT NOT NULL,
      period_start TEXT NOT NULL,
      period_end TEXT NOT NULL,
      statement_balance_coefficient TEXT,
      statement_balance_scale INTEGER CHECK(statement_balance_scale IS NULL OR statement_balance_scale >= 0),
      statement_balance_currency TEXT,
      status TEXT NOT NULL,
      description TEXT,
      external_reference TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK(period_end >= period_start),
      CHECK (
        (statement_balance_coefficient IS NULL) =
        (statement_balance_scale IS NULL)
        AND
        (statement_balance_scale IS NULL) =
        (statement_balance_currency IS NULL)
      ),
      CHECK (
        statement_balance_currency IS NULL
        OR statement_balance_currency = payment_currency
      )
    );

CREATE INDEX payment_settlements_payment_source_period_idx
  ON payment_settlements(payment_source_id, period_start, period_end);

CREATE INDEX payment_settlements_payment_date_idx
  ON payment_settlements(payment_date);

CREATE INDEX transactions_payment_source_date_idx
  ON transactions(payment_source_id, transaction_date);

CREATE TRIGGER payment_settlements_tombstone AFTER DELETE ON payment_settlements
BEGIN
  INSERT INTO entity_tombstones(entity_type, entity_id, deleted_at)
  VALUES('payment_settlements', OLD.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
  ON CONFLICT(entity_type, entity_id)
  DO UPDATE SET deleted_at = excluded.deleted_at;
END;

CREATE TRIGGER payment_settlements_tombstone_clear AFTER INSERT ON payment_settlements
BEGIN
  DELETE FROM entity_tombstones
  WHERE entity_type = 'payment_settlements' AND entity_id = NEW.id;
END;

-- BUTLERLY_MERCHANT_ALIAS_GUARDS_BEGIN
-- Prevent new conflicts without deleting or choosing between historical aliases.
-- Only the validated backup writer uses this transaction-scoped marker.
CREATE TABLE IF NOT EXISTS merchant_alias_restore_context (
  id INTEGER PRIMARY KEY NOT NULL CHECK(id = 1)
);

CREATE INDEX IF NOT EXISTS idx_merchant_aliases_descriptor
  ON merchant_aliases(normalized_alias, payment_source_id, status, merchant_id);

CREATE TRIGGER IF NOT EXISTS merchant_alias_integrity_insert
BEFORE INSERT ON merchant_aliases
WHEN (EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE (a.id = NEW.id AND a.merchant_id <> NEW.merchant_id)
     OR (a.id <> NEW.id AND a.merchant_id = NEW.merchant_id
         AND a.normalized_alias = NEW.normalized_alias
         AND a.payment_source_id IS NEW.payment_source_id
         AND a.status = NEW.status)
) OR (NEW.status = 'active' AND NEW.provenance <> 'inferred' AND NOT EXISTS (
  SELECT 1 FROM merchant_alias_restore_context WHERE id = 1
) AND (
  EXISTS (
    SELECT 1 FROM merchant_aliases a
    WHERE a.normalized_alias = NEW.normalized_alias
      AND a.payment_source_id IS NEW.payment_source_id
      AND a.status = 'active' AND a.provenance <> 'inferred' AND a.merchant_id <> NEW.merchant_id
  ) OR EXISTS (
    SELECT 1 FROM merchants m
    WHERE NEW.payment_source_id IS NULL
      AND m.normalized_name = NEW.normalized_alias
      AND m.status = 'active' AND m.id <> NEW.merchant_id
  )
)))
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_alias_integrity_update
BEFORE UPDATE OF id, merchant_id, normalized_alias, payment_source_id, status, provenance ON merchant_aliases
WHEN NEW.id <> OLD.id OR NEW.merchant_id <> OLD.merchant_id OR EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE a.id <> OLD.id AND a.merchant_id = NEW.merchant_id
    AND a.normalized_alias = NEW.normalized_alias
    AND a.payment_source_id IS NEW.payment_source_id
    AND a.status = NEW.status
) OR (
  NEW.status = 'active' AND NEW.provenance <> 'inferred' AND
  NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1) AND
  (NEW.normalized_alias <> OLD.normalized_alias OR
   NEW.payment_source_id IS NOT OLD.payment_source_id OR
   NEW.status <> OLD.status OR NEW.provenance <> OLD.provenance)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_alias
        AND a.payment_source_id IS NEW.payment_source_id
        AND a.status = 'active' AND a.provenance <> 'inferred' AND a.merchant_id <> NEW.merchant_id
    ) OR EXISTS (
      SELECT 1 FROM merchants m
      WHERE NEW.payment_source_id IS NULL
        AND m.normalized_name = NEW.normalized_alias
        AND m.status = 'active' AND m.id <> NEW.merchant_id
    )
  )
)
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_name_alias_integrity_insert
BEFORE INSERT ON merchants
WHEN NEW.status = 'active'
  AND NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1)
  AND EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE a.normalized_alias = NEW.normalized_name
    AND a.payment_source_id IS NULL
    AND a.status = 'active' AND a.provenance <> 'inferred' AND a.merchant_id <> NEW.id
)
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_name_alias_integrity_update
BEFORE UPDATE OF normalized_name, status ON merchants
WHEN NEW.status = 'active'
  AND NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1)
  AND (NEW.normalized_name <> OLD.normalized_name OR NEW.status <> OLD.status)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_name
        AND a.payment_source_id IS NULL
        AND a.status = 'active' AND a.provenance <> 'inferred' AND a.merchant_id <> NEW.id
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchant_aliases b ON a.normalized_alias = b.normalized_alias
      WHERE a.merchant_id = NEW.id AND b.merchant_id <> NEW.id
        AND a.payment_source_id IS NULL
        AND b.payment_source_id IS NULL
        AND a.status = 'active' AND b.status = 'active'
        AND a.provenance <> 'inferred' AND b.provenance <> 'inferred'
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchants m ON a.normalized_alias = m.normalized_name
      WHERE a.merchant_id = NEW.id AND m.id <> NEW.id
        AND a.payment_source_id IS NULL
        AND a.status = 'active' AND m.status = 'active'
        AND a.provenance <> 'inferred'
    )
  )
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;
-- BUTLERLY_MERCHANT_ALIAS_GUARDS_END
