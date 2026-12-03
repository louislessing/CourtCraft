-- ============================================================
-- COURT FILING TRACKER — Tool 11 (Prompt Block 5.5)
-- Extends filings table with all mandatory fields.
-- Extends alerts table with Tool 11 required columns.
-- Adds immutable confirmation_ref enforcement.
-- ============================================================

-- ─── Extend filings table with all Prompt Block 5.5 fields ──────────────────
-- (filing_id, case_id, document_id, document_name, filing_date,
--  filing_method, confirmation_ref, deadline, status, overdue_flag
--  already exist from unified_data_spine — add missing columns only)

ALTER TABLE public.filings
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS hearing_id UUID REFERENCES public.hearings(hearing_id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS hearing_type TEXT,
  ADD COLUMN IF NOT EXISTS hearing_date DATE,
  ADD COLUMN IF NOT EXISTS confirmation_locked BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP;

-- Ensure status CHECK constraint covers all 6 Prompt Block 5.5 values
-- Drop old constraint if it exists with different values
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'filings'
    AND constraint_name = 'filings_status_check'
  ) THEN
    ALTER TABLE public.filings DROP CONSTRAINT filings_status_check;
  END IF;
END;
$$;

ALTER TABLE public.filings
  ADD CONSTRAINT filings_status_check
  CHECK (status IN ('Pending', 'Submitted', 'Confirmed', 'Overdue', 'Rejected', 'Re-filed'));

-- Ensure filing_method CHECK constraint covers all 4 Prompt Block 5.5 methods
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'filings'
    AND constraint_name = 'filings_filing_method_check'
  ) THEN
    ALTER TABLE public.filings DROP CONSTRAINT filings_filing_method_check;
  END IF;
END;
$$;

ALTER TABLE public.filings
  ADD CONSTRAINT filings_filing_method_check
  CHECK (filing_method IN (
    'HMCTS Online Portal',
    'Email to Court Office',
    'Personal Delivery',
    'Recorded Post'
  ));

-- ─── Governing Rule 4: Immutable confirmation_ref ────────────────────────────
-- Once confirmation_ref is set, it cannot be modified.
CREATE OR REPLACE FUNCTION public.protect_confirmation_ref()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  -- If confirmation_ref was already set, prevent any change
  IF OLD.confirmation_ref IS NOT NULL
     AND OLD.confirmation_ref <> ''
     AND NEW.confirmation_ref IS DISTINCT FROM OLD.confirmation_ref THEN
    RAISE EXCEPTION 'confirmation_ref is immutable — cannot be modified once entered (Governing Rule 4)';
  END IF;
  -- Lock confirmation once set
  IF NEW.confirmation_ref IS NOT NULL AND NEW.confirmation_ref <> '' THEN
    NEW.confirmation_locked := TRUE;
  END IF;
  NEW.updated_at := CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_confirmation_ref ON public.filings;
CREATE TRIGGER trg_protect_confirmation_ref
  BEFORE UPDATE ON public.filings
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_confirmation_ref();

-- Auto-set updated_at on insert
CREATE OR REPLACE FUNCTION public.set_filings_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_filings_updated_at ON public.filings;
CREATE TRIGGER trg_filings_updated_at
  BEFORE INSERT ON public.filings
  FOR EACH ROW
  EXECUTE FUNCTION public.set_filings_updated_at();

-- ─── Extend existing alerts table with Tool 11 required columns ──────────────
-- The alerts table already exists from unified_data_spine (20260606012330).
-- That migration created: alert_id, case_id, alert_type, alert_message,
-- priority, due_date, tool_link, dismissed, created_at.
-- Tool 11 API route uses: type, message, tool, user_id, resolved,
-- resolved_at, record_id — add these columns if they don't exist.

ALTER TABLE public.alerts
  ADD COLUMN IF NOT EXISTS type TEXT,
  ADD COLUMN IF NOT EXISTS message TEXT,
  ADD COLUMN IF NOT EXISTS tool TEXT DEFAULT 'court_filing_tracker',
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS record_id UUID,
  ADD COLUMN IF NOT EXISTS resolved BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS resolved_at TIMESTAMPTZ;

-- Ensure priority CHECK constraint is present (unified_data_spine may not have it)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'alerts'
    AND constraint_name = 'alerts_priority_check'
  ) THEN
    ALTER TABLE public.alerts
      ADD CONSTRAINT alerts_priority_check
      CHECK (priority IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL'));
  END IF;
END;
$$;

-- Unique constraint to prevent duplicate overdue alerts per filing
-- Wrapped in DO block to ensure column existence before index creation
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE tablename = 'alerts'
    AND indexname = 'idx_alerts_record_type_unique'
  ) THEN
    CREATE UNIQUE INDEX idx_alerts_record_type_unique
      ON public.alerts(record_id, type)
      WHERE record_id IS NOT NULL;
  END IF;
END;
$$;

-- ─── Extend audit_log with record_id column ──────────────────────────────────
-- audit_log from unified_data_spine has no record_id column.
-- Tool 11 needs to index audit_log by (tool, record_id) for filing queries.
ALTER TABLE public.audit_log
  ADD COLUMN IF NOT EXISTS record_id UUID;

-- ─── RLS for alerts ──────────────────────────────────────────────────────────
ALTER TABLE public.alerts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_alerts" ON public.alerts;
CREATE POLICY "users_manage_own_alerts"
ON public.alerts
FOR ALL
TO authenticated
USING (
  user_id = auth.uid()
  OR case_id IN (
    SELECT id FROM public.cases WHERE user_id = auth.uid()
  )
)
WITH CHECK (
  user_id = auth.uid()
  OR case_id IN (
    SELECT id FROM public.cases WHERE user_id = auth.uid()
  )
);

-- ─── RLS for filings ─────────────────────────────────────────────────────────
ALTER TABLE public.filings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_filings" ON public.filings;
CREATE POLICY "users_manage_own_filings"
ON public.filings
FOR ALL
TO authenticated
USING (
  user_id = auth.uid()
  OR case_id IN (
    SELECT id FROM public.cases WHERE user_id = auth.uid()
  )
)
WITH CHECK (
  user_id = auth.uid()
  OR case_id IN (
    SELECT id FROM public.cases WHERE user_id = auth.uid()
  )
);

-- ─── Vault table extensions (confirmation storage) ───────────────────────────
ALTER TABLE public.vault
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS encryption_status TEXT DEFAULT 'encrypted',
  ADD COLUMN IF NOT EXISTS doc_id UUID REFERENCES public.documents(id) ON DELETE SET NULL;

-- ─── Indexes ─────────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_filings_case_id
  ON public.filings(case_id);

CREATE INDEX IF NOT EXISTS idx_filings_status
  ON public.filings(status);

CREATE INDEX IF NOT EXISTS idx_filings_overdue
  ON public.filings(overdue_flag)
  WHERE overdue_flag = TRUE;

CREATE INDEX IF NOT EXISTS idx_filings_deadline
  ON public.filings(deadline);

CREATE INDEX IF NOT EXISTS idx_filings_user_id
  ON public.filings(user_id);

CREATE INDEX IF NOT EXISTS idx_alerts_user_unresolved
  ON public.alerts(user_id, resolved)
  WHERE resolved = FALSE;

CREATE INDEX IF NOT EXISTS idx_alerts_case_id_tool11
  ON public.alerts(case_id);

CREATE INDEX IF NOT EXISTS idx_alerts_priority_critical
  ON public.alerts(priority)
  WHERE priority = 'CRITICAL';

-- Audit log index for court_filing_tracker tool queries
-- record_id column added above via ALTER TABLE before this index is created
CREATE INDEX IF NOT EXISTS idx_audit_log_filing_tool
  ON public.audit_log(tool, record_id)
  WHERE tool = 'court_filing_tracker';
