-- ============================================================
-- COURT FILING TRACKER — add Tool 11 columns to court_filings
-- The Tool 11 API reads and writes these on court_filings, but the
-- earlier Tool 11 migration only extended the unused "filings" table.
-- ============================================================

ALTER TABLE public.court_filings
  ADD COLUMN IF NOT EXISTS document_id UUID,
  ADD COLUMN IF NOT EXISTS document_name TEXT,
  ADD COLUMN IF NOT EXISTS filing_date DATE,
  ADD COLUMN IF NOT EXISTS filing_method TEXT,
  ADD COLUMN IF NOT EXISTS confirmation_ref TEXT,
  ADD COLUMN IF NOT EXISTS confirmation_locked BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS deadline DATE,
  ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'Pending',
  ADD COLUMN IF NOT EXISTS overdue_flag BOOLEAN DEFAULT FALSE;

UPDATE public.court_filings
SET
  document_name = COALESCE(document_name, document_title),
  filing_date = COALESCE(filing_date, submission_date::date),
  status = CASE lower(COALESCE(response_status, ''))
    WHEN 'submitted' THEN 'Submitted'
    WHEN 'confirmed' THEN 'Confirmed'
    WHEN 'overdue' THEN 'Overdue'
    WHEN 'rejected' THEN 'Rejected'
    WHEN 're-filed' THEN 'Re-filed'
    ELSE 'Pending'
  END
WHERE document_name IS NULL OR filing_date IS NULL OR status IS NULL OR status = 'Pending';

UPDATE public.court_filings SET overdue_flag = FALSE WHERE overdue_flag IS NULL;

-- Governing Rule 4: confirmation_ref is immutable once entered
CREATE OR REPLACE FUNCTION public.protect_court_filing_confirmation_ref()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.confirmation_ref IS NOT NULL
     AND OLD.confirmation_ref <> ''
     AND NEW.confirmation_ref IS DISTINCT FROM OLD.confirmation_ref THEN
    RAISE EXCEPTION 'confirmation_ref is immutable — cannot be modified once entered (Governing Rule 4)';
  END IF;
  IF NEW.confirmation_ref IS NOT NULL AND NEW.confirmation_ref <> '' THEN
    NEW.confirmation_locked := TRUE;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_court_filing_confirmation_ref ON public.court_filings;
CREATE TRIGGER trg_protect_court_filing_confirmation_ref
  BEFORE UPDATE ON public.court_filings
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_court_filing_confirmation_ref();

CREATE INDEX IF NOT EXISTS idx_court_filings_overdue
  ON public.court_filings(overdue_flag)
  WHERE overdue_flag = TRUE;

CREATE INDEX IF NOT EXISTS idx_court_filings_deadline
  ON public.court_filings(deadline);

NOTIFY pgrst, 'reload schema';
