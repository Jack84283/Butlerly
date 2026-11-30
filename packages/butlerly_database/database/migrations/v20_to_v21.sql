ALTER TABLE statement_rows ADD COLUMN merchant_descriptor TEXT;
UPDATE statement_rows
SET merchant_descriptor = description
WHERE merchant_descriptor IS NULL;
