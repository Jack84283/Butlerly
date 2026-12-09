-- Prevent new conflicts without deleting or choosing between historical aliases.
CREATE INDEX IF NOT EXISTS idx_merchant_aliases_descriptor
  ON merchant_aliases(normalized_alias, status, merchant_id);

CREATE TRIGGER IF NOT EXISTS merchant_alias_integrity_insert
BEFORE INSERT ON merchant_aliases
WHEN (EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE (a.id = NEW.id AND a.merchant_id <> NEW.merchant_id)
     OR (a.id <> NEW.id AND a.merchant_id = NEW.merchant_id
         AND a.normalized_alias = NEW.normalized_alias)
) OR (NEW.status = 'active' AND (
  EXISTS (
    SELECT 1 FROM merchant_aliases a
    WHERE a.normalized_alias = NEW.normalized_alias
      AND a.status = 'active' AND a.merchant_id <> NEW.merchant_id
  ) OR EXISTS (
    SELECT 1 FROM merchants m
    WHERE m.normalized_name = NEW.normalized_alias
      AND m.status = 'active' AND m.id <> NEW.merchant_id
  )
)))
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_alias_integrity_update
BEFORE UPDATE OF merchant_id, normalized_alias, status ON merchant_aliases
WHEN NEW.merchant_id <> OLD.merchant_id OR (
  NEW.status = 'active' AND
  (NEW.normalized_alias <> OLD.normalized_alias OR NEW.status <> OLD.status)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_alias
        AND a.status = 'active' AND a.merchant_id <> NEW.merchant_id
    ) OR EXISTS (
      SELECT 1 FROM merchants m
      WHERE m.normalized_name = NEW.normalized_alias
        AND m.status = 'active' AND m.id <> NEW.merchant_id
    )
  )
)
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_name_alias_integrity_insert
BEFORE INSERT ON merchants
WHEN NEW.status = 'active' AND EXISTS (
  SELECT 1 FROM merchant_aliases a
  WHERE a.normalized_alias = NEW.normalized_name
    AND a.status = 'active' AND a.merchant_id <> NEW.id
)
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;

CREATE TRIGGER IF NOT EXISTS merchant_name_alias_integrity_update
BEFORE UPDATE OF normalized_name, status ON merchants
WHEN NEW.status = 'active'
  AND (NEW.normalized_name <> OLD.normalized_name OR NEW.status <> OLD.status)
  AND (
    EXISTS (
      SELECT 1 FROM merchant_aliases a
      WHERE a.normalized_alias = NEW.normalized_name
        AND a.status = 'active' AND a.merchant_id <> NEW.id
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchant_aliases b ON a.normalized_alias = b.normalized_alias
      WHERE a.merchant_id = NEW.id AND b.merchant_id <> NEW.id
        AND a.status = 'active' AND b.status = 'active'
    ) OR EXISTS (
      SELECT 1 FROM merchant_aliases a
      JOIN merchants m ON a.normalized_alias = m.normalized_name
      WHERE a.merchant_id = NEW.id AND m.id <> NEW.id
        AND a.status = 'active' AND m.status = 'active'
    )
  )
BEGIN
  SELECT RAISE(ABORT, 'merchant alias conflict');
END;
