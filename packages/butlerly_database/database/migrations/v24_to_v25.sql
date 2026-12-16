-- Add source-scoped merchant aliases while preserving every v24 alias as global.
DROP TRIGGER IF EXISTS merchant_name_alias_integrity_insert;
DROP TRIGGER IF EXISTS merchant_name_alias_integrity_update;
DROP TRIGGER IF EXISTS merchant_alias_integrity_insert;
DROP TRIGGER IF EXISTS merchant_alias_integrity_update;

CREATE TABLE merchant_aliases_v25 (
  id TEXT PRIMARY KEY NOT NULL,
  merchant_id TEXT NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  alias TEXT NOT NULL,
  normalized_alias TEXT NOT NULL,
  payment_source_id TEXT REFERENCES payment_sources(id),
  status TEXT NOT NULL DEFAULT 'active',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

INSERT INTO merchant_aliases_v25 (
  id, merchant_id, alias, normalized_alias, payment_source_id,
  status, created_at, updated_at
)
SELECT
  id, merchant_id, alias,
  CASE
    WHEN lower(replace(replace(trim(legacy.alias), ' ', ''), char(9), '')) LIKE 'sq*%'
      AND lower(legacy.normalized_alias) LIKE 'sq %'
      AND NOT EXISTS (
        SELECT 1 FROM merchant_aliases existing
        WHERE existing.id <> legacy.id
          AND existing.merchant_id = legacy.merchant_id
          AND existing.normalized_alias = ltrim(substr(legacy.normalized_alias, 4))
      )
    THEN ltrim(substr(legacy.normalized_alias, 4))
    ELSE legacy.normalized_alias
  END,
  NULL,
  status, created_at, updated_at
FROM merchant_aliases legacy;

-- v24 normalization retained Square's explicit `SQ *` marker as `sq `.
-- Re-key historical classification evidence using the persisted raw source.
UPDATE transactions
SET normalized_description = ltrim(substr(normalized_description, 4))
WHERE lower(
    replace(
      replace(trim(COALESCE(description, raw_counterparty, '')), ' ', ''),
      char(9),
      ''
    )
  ) LIKE 'sq*%'
  AND lower(normalized_description) LIKE 'sq %';

DROP TABLE merchant_aliases;
ALTER TABLE merchant_aliases_v25 RENAME TO merchant_aliases;

CREATE INDEX idx_merchant_aliases_merchant
  ON merchant_aliases(merchant_id, status);

CREATE INDEX idx_merchant_aliases_descriptor
  ON merchant_aliases(normalized_alias, payment_source_id, status, merchant_id);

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

CREATE TRIGGER merchant_alias_integrity_insert
BEFORE INSERT ON merchant_aliases
WHEN (EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE (a.id = NEW.id AND a.merchant_id <> NEW.merchant_id)
     OR (a.id <> NEW.id AND a.merchant_id = NEW.merchant_id
         AND a.normalized_alias = NEW.normalized_alias
         AND a.payment_source_id IS NEW.payment_source_id)
) OR (NEW.status = 'active' AND NOT EXISTS (
  SELECT 1 FROM merchant_alias_restore_context WHERE id = 1
) AND (
  EXISTS (
    SELECT 1 FROM merchant_aliases a
    WHERE a.normalized_alias = NEW.normalized_alias
      AND a.payment_source_id IS NEW.payment_source_id
      AND a.status = 'active' AND a.merchant_id <> NEW.merchant_id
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

CREATE TRIGGER merchant_alias_integrity_update
BEFORE UPDATE OF id, merchant_id, normalized_alias, payment_source_id, status
ON merchant_aliases
WHEN NEW.id <> OLD.id OR NEW.merchant_id <> OLD.merchant_id OR EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE a.id <> OLD.id AND a.merchant_id = NEW.merchant_id
    AND a.normalized_alias = NEW.normalized_alias
    AND a.payment_source_id IS NEW.payment_source_id
) OR (
  NEW.status = 'active' AND
  NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1) AND
  (NEW.normalized_alias <> OLD.normalized_alias OR
   NEW.payment_source_id IS NOT OLD.payment_source_id OR
   NEW.status <> OLD.status)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_alias
        AND a.payment_source_id IS NEW.payment_source_id
        AND a.status = 'active' AND a.merchant_id <> NEW.merchant_id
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

CREATE TRIGGER merchant_name_alias_integrity_insert
BEFORE INSERT ON merchants
WHEN NEW.status = 'active'
  AND NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1)
  AND EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE a.normalized_alias = NEW.normalized_name
    AND a.payment_source_id IS NULL
    AND a.status = 'active' AND a.merchant_id <> NEW.id
)
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER merchant_name_alias_integrity_update
BEFORE UPDATE OF normalized_name, status ON merchants
WHEN NEW.status = 'active'
  AND NOT EXISTS (SELECT 1 FROM merchant_alias_restore_context WHERE id = 1)
  AND (NEW.normalized_name <> OLD.normalized_name OR NEW.status <> OLD.status)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_name
        AND a.payment_source_id IS NULL
        AND a.status = 'active' AND a.merchant_id <> NEW.id
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchant_aliases b ON a.normalized_alias = b.normalized_alias
      WHERE a.merchant_id = NEW.id AND b.merchant_id <> NEW.id
        AND a.payment_source_id IS NULL
        AND b.payment_source_id IS NULL
        AND a.status = 'active' AND b.status = 'active'
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchants m ON a.normalized_alias = m.normalized_name
      WHERE a.merchant_id = NEW.id AND m.id <> NEW.id
        AND a.payment_source_id IS NULL
        AND a.status = 'active' AND m.status = 'active'
    )
  )
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;
