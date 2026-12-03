-- ============================================================
-- UNIFIED DATA SPINE — Prompt Block 3.1
-- CourtCraftAdvocate — Full Schema Implementation
-- Every table includes case_id as mandatory foreign key.
-- audit_log is IMMUTABLE — no DELETE or UPDATE ever permitted.
-- ============================================================

-- ============================================================
-- SECTION 1: EXTEND EXISTING TABLES
-- Add missing columns to cases, documents, communications,
-- gdpr_requests without touching existing data.
-- ============================================================

-- 1a. CASES — add missing unified spine columns
ALTER TABLE public.cases
  ADD COLUMN IF NOT EXISTS court TEXT,
  ADD COLUMN IF NOT EXISTS children JSONB DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS miam_completed BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS cafcass_involved BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS pd12j_applies BOOLEAN DEFAULT FALSE;

-- Normalise case_type values to match the unified spine vocabulary
-- (existing rows keep their values; new rows use the new vocabulary)
-- No data migration needed — TEXT column accepts any value.

-- 1b. DOCUMENTS — add missing unified spine columns
ALTER TABLE public.documents
  ADD COLUMN IF NOT EXISTS doc_type TEXT,
  ADD COLUMN IF NOT EXISTS doc_name TEXT,
  ADD COLUMN IF NOT EXISTS upload_date TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  ADD COLUMN IF NOT EXISTS source_tool TEXT,
  ADD COLUMN IF NOT EXISTS file_path TEXT,
  ADD COLUMN IF NOT EXISTS vault_status BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS pushed_to TEXT[] DEFAULT '{}'::TEXT[],
  ADD COLUMN IF NOT EXISTS frozen BOOLEAN DEFAULT TRUE;

-- 1c. COMMUNICATIONS — add missing unified spine columns
ALTER TABLE public.communications
  ADD COLUMN IF NOT EXISTS comm_time TIME,
  ADD COLUMN IF NOT EXISTS comm_type TEXT,
  ADD COLUMN IF NOT EXISTS parties TEXT,
  ADD COLUMN IF NOT EXISTS summary TEXT,
  ADD COLUMN IF NOT EXISTS verbatim_extract TEXT,
  ADD COLUMN IF NOT EXISTS flagged BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS response_required BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS response_deadline DATE,
  ADD COLUMN IF NOT EXISTS response_date DATE;

-- 1d. GDPR_REQUESTS — add missing unified spine columns
ALTER TABLE public.gdpr_requests
  ADD COLUMN IF NOT EXISTS case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS right_type TEXT,
  ADD COLUMN IF NOT EXISTS requested_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  ADD COLUMN IF NOT EXISTS processed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS deadline DATE,
  ADD COLUMN IF NOT EXISTS confirmation_sent BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS audit_entry UUID;
-- audit_entry FK to audit_log added after audit_log table is created (see below)

-- ============================================================
-- SECTION 2: NEW TABLES
-- hearings, filings, costs, outcomes, alerts, vault,
-- audit_log, sessions
-- ============================================================

-- 2a. HEARINGS
CREATE TABLE IF NOT EXISTS public.hearings (
  hearing_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id          UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  hearing_type     TEXT NOT NULL,
  hearing_date     DATE NOT NULL,
  hearing_time     TIME,
  court            TEXT,
  judge            TEXT,
  bundle_deadline  DATE,
  checklist_id     UUID,
  outcome_recorded BOOLEAN DEFAULT FALSE,
  created_at       TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 2b. FILINGS
CREATE TABLE IF NOT EXISTS public.filings (
  filing_id        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id          UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  document_id      UUID REFERENCES public.documents(id) ON DELETE SET NULL,
  document_name    TEXT NOT NULL,
  filing_date      DATE NOT NULL,
  filing_method    TEXT NOT NULL,
  confirmation_ref TEXT,
  deadline         DATE,
  status           TEXT NOT NULL DEFAULT 'Pending',
  overdue_flag     BOOLEAN DEFAULT FALSE,
  created_at       TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 2c. COSTS
CREATE TABLE IF NOT EXISTS public.costs (
  cost_id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id          UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  category         TEXT NOT NULL,
  amount           DECIMAL(10,2) NOT NULL,
  currency         TEXT NOT NULL DEFAULT 'GBP',
  date             DATE NOT NULL,
  payee            TEXT,
  invoice_ref      TEXT,
  paid_status      TEXT NOT NULL DEFAULT 'Unpaid',
  notes            TEXT,
  created_at       TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 2d. OUTCOMES
-- Note: distinct from existing case_outcomes table which tracks simple win/loss.
-- This table records detailed hearing outcomes per the unified spine spec.
CREATE TABLE IF NOT EXISTS public.outcomes (
  outcome_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id          UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  hearing_id       UUID REFERENCES public.hearings(hearing_id) ON DELETE SET NULL,
  outcome_date     DATE NOT NULL,
  hearing_type     TEXT,
  outcome_type     TEXT NOT NULL,
  order_made       BOOLEAN DEFAULT FALSE,
  order_summary    TEXT,
  specific_orders  TEXT[] DEFAULT '{}'::TEXT[],
  conditions       TEXT,
  undertakings     TEXT,
  penal_notice     BOOLEAN DEFAULT FALSE,
  next_steps       TEXT,
  appeal_deadline  DATE,
  compliance_items JSONB DEFAULT '{}'::jsonb,
  created_at       TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 2e. ALERTS
CREATE TABLE IF NOT EXISTS public.alerts (
  alert_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id          UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  alert_type       TEXT NOT NULL,
  alert_message    TEXT NOT NULL,
  priority         TEXT NOT NULL DEFAULT 'MEDIUM',
  due_date         DATE,
  tool_link        TEXT,
  dismissed        BOOLEAN DEFAULT FALSE,
  created_at       TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 2f. VAULT
CREATE TABLE IF NOT EXISTS public.vault (
  vault_id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id           UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  doc_id            UUID REFERENCES public.documents(id) ON DELETE SET NULL,
  stored_at         TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  encryption_status TEXT NOT NULL DEFAULT 'encrypted',
  special_category  BOOLEAN DEFAULT FALSE,
  access_log        JSONB[] DEFAULT '{}'::JSONB[]
);

-- 2g. AUDIT_LOG — IMMUTABLE
-- No record in audit_log may ever be deleted or updated.
-- RLS enforces INSERT-only for authenticated users.
-- No UPDATE or DELETE policies are created.
CREATE TABLE IF NOT EXISTS public.audit_log (
  log_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id      UUID NOT NULL REFERENCES public.cases(id) ON DELETE RESTRICT,
  action       TEXT NOT NULL,
  tool         TEXT,
  user_id      TEXT NOT NULL,
  timestamp    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  before_state JSONB,
  after_state  JSONB
);

-- 2h. SESSIONS
CREATE TABLE IF NOT EXISTS public.sessions (
  session_id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id             UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  tool                TEXT NOT NULL,
  document_type       TEXT,
  document_name       TEXT,
  last_section        TEXT,
  content_checkpoint  TEXT,
  created_at          TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  completed           BOOLEAN DEFAULT FALSE
);

-- ============================================================
-- SECTION 3: DEFERRED FOREIGN KEY — gdpr_requests → audit_log
-- ============================================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'gdpr_requests_audit_entry_fkey'
      AND table_name = 'gdpr_requests'
      AND table_schema = 'public'
  ) THEN
    ALTER TABLE public.gdpr_requests
      ADD CONSTRAINT gdpr_requests_audit_entry_fkey
      FOREIGN KEY (audit_entry) REFERENCES public.audit_log(log_id) ON DELETE SET NULL;
  END IF;
END $$;

-- ============================================================
-- SECTION 4: BUNDLE DEADLINE TRIGGER (PD27A 2026 — 5 working days)
-- Auto-calculates bundle_deadline on hearings insert/update.
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_bundle_deadline(hearing_date DATE)
RETURNS DATE
LANGUAGE plpgsql
IMMUTABLE
AS $func$
DECLARE
  working_days_remaining INTEGER := 5;
  check_date DATE := hearing_date - INTERVAL '1 day';
BEGIN
  WHILE working_days_remaining > 0 LOOP
    -- Skip weekends (0=Sunday, 6=Saturday in EXTRACT DOW)
    IF EXTRACT(DOW FROM check_date) NOT IN (0, 6) THEN
      working_days_remaining := working_days_remaining - 1;
    END IF;
    IF working_days_remaining > 0 THEN
      check_date := check_date - INTERVAL '1 day';
    END IF;
  END LOOP;
  RETURN check_date;
END;
$func$;

CREATE OR REPLACE FUNCTION public.set_bundle_deadline()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF NEW.bundle_deadline IS NULL AND NEW.hearing_date IS NOT NULL THEN
    NEW.bundle_deadline := public.calculate_bundle_deadline(NEW.hearing_date);
  END IF;
  RETURN NEW;
END;
$func$;

DROP TRIGGER IF EXISTS trg_set_bundle_deadline ON public.hearings;
CREATE TRIGGER trg_set_bundle_deadline
  BEFORE INSERT OR UPDATE ON public.hearings
  FOR EACH ROW EXECUTE FUNCTION public.set_bundle_deadline();

-- ============================================================
-- SECTION 5: APPEAL DEADLINE TRIGGER (FPR 2010 r.30.4 — +21 days)
-- Auto-calculates appeal_deadline on outcomes insert/update.
-- ============================================================
CREATE OR REPLACE FUNCTION public.set_appeal_deadline()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF NEW.appeal_deadline IS NULL AND NEW.outcome_date IS NOT NULL THEN
    NEW.appeal_deadline := NEW.outcome_date + INTERVAL '21 days';
  END IF;
  RETURN NEW;
END;
$func$;

DROP TRIGGER IF EXISTS trg_set_appeal_deadline ON public.outcomes;
CREATE TRIGGER trg_set_appeal_deadline
  BEFORE INSERT OR UPDATE ON public.outcomes
  FOR EACH ROW EXECUTE FUNCTION public.set_appeal_deadline();

-- ============================================================
-- SECTION 6: GDPR DEADLINE TRIGGER (Article 12 UK GDPR — +30 days)
-- Auto-calculates deadline on gdpr_requests insert.
-- ============================================================
CREATE OR REPLACE FUNCTION public.set_gdpr_deadline()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF NEW.deadline IS NULL AND NEW.requested_at IS NOT NULL THEN
    NEW.deadline := (NEW.requested_at + INTERVAL '30 days')::DATE;
  END IF;
  RETURN NEW;
END;
$func$;

DROP TRIGGER IF EXISTS trg_set_gdpr_deadline ON public.gdpr_requests;
CREATE TRIGGER trg_set_gdpr_deadline
  BEFORE INSERT OR UPDATE ON public.gdpr_requests
  FOR EACH ROW EXECUTE FUNCTION public.set_gdpr_deadline();

-- ============================================================
-- SECTION 7: AUDIT_LOG IMMUTABILITY ENFORCEMENT
-- Prevent any UPDATE or DELETE on audit_log via trigger.
-- ============================================================
CREATE OR REPLACE FUNCTION public.prevent_audit_log_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  RAISE EXCEPTION 'audit_log is immutable: records may not be updated or deleted. (FPR 2010 compliance)';
  RETURN NULL;
END;
$func$;

DROP TRIGGER IF EXISTS trg_prevent_audit_log_update ON public.audit_log;
CREATE TRIGGER trg_prevent_audit_log_update
  BEFORE UPDATE ON public.audit_log
  FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_log_mutation();

DROP TRIGGER IF EXISTS trg_prevent_audit_log_delete ON public.audit_log;
CREATE TRIGGER trg_prevent_audit_log_delete
  BEFORE DELETE ON public.audit_log
  FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_log_mutation();

-- ============================================================
-- SECTION 8: INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_hearings_case_id ON public.hearings(case_id);
CREATE INDEX IF NOT EXISTS idx_hearings_hearing_date ON public.hearings(hearing_date);
CREATE INDEX IF NOT EXISTS idx_filings_case_id ON public.filings(case_id);
CREATE INDEX IF NOT EXISTS idx_filings_status ON public.filings(status);
CREATE INDEX IF NOT EXISTS idx_costs_case_id ON public.costs(case_id);
CREATE INDEX IF NOT EXISTS idx_outcomes_case_id ON public.outcomes(case_id);
CREATE INDEX IF NOT EXISTS idx_outcomes_hearing_id ON public.outcomes(hearing_id);
CREATE INDEX IF NOT EXISTS idx_alerts_case_id ON public.alerts(case_id);
CREATE INDEX IF NOT EXISTS idx_alerts_priority ON public.alerts(priority);
CREATE INDEX IF NOT EXISTS idx_alerts_dismissed ON public.alerts(dismissed);
CREATE INDEX IF NOT EXISTS idx_vault_case_id ON public.vault(case_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_case_id ON public.audit_log(case_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_timestamp ON public.audit_log(timestamp);
CREATE INDEX IF NOT EXISTS idx_sessions_case_id ON public.sessions(case_id);
CREATE INDEX IF NOT EXISTS idx_sessions_completed ON public.sessions(completed);
CREATE INDEX IF NOT EXISTS idx_gdpr_requests_case_id ON public.gdpr_requests(case_id);
CREATE INDEX IF NOT EXISTS idx_documents_case_id ON public.documents(case_id);
CREATE INDEX IF NOT EXISTS idx_communications_case_id ON public.communications(case_id);

-- ============================================================
-- SECTION 9: ENABLE ROW LEVEL SECURITY
-- ============================================================
ALTER TABLE public.hearings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.filings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.costs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.outcomes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vault ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- SECTION 10: RLS POLICIES
-- All policies gate access via cases.user_id = auth.uid()
-- audit_log: INSERT only — no UPDATE or DELETE policies.
-- ============================================================

-- HEARINGS — users access hearings for their own cases
DROP POLICY IF EXISTS "users_manage_own_hearings" ON public.hearings;
CREATE POLICY "users_manage_own_hearings"
ON public.hearings
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = hearings.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = hearings.case_id
      AND c.user_id = auth.uid()
  )
);

-- FILINGS — users access filings for their own cases
DROP POLICY IF EXISTS "users_manage_own_filings" ON public.filings;
CREATE POLICY "users_manage_own_filings"
ON public.filings
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = filings.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = filings.case_id
      AND c.user_id = auth.uid()
  )
);

-- COSTS — users access costs for their own cases
DROP POLICY IF EXISTS "users_manage_own_costs" ON public.costs;
CREATE POLICY "users_manage_own_costs"
ON public.costs
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = costs.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = costs.case_id
      AND c.user_id = auth.uid()
  )
);

-- OUTCOMES — users access outcomes for their own cases
DROP POLICY IF EXISTS "users_manage_own_outcomes" ON public.outcomes;
CREATE POLICY "users_manage_own_outcomes"
ON public.outcomes
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = outcomes.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = outcomes.case_id
      AND c.user_id = auth.uid()
  )
);

-- ALERTS — users access alerts for their own cases
DROP POLICY IF EXISTS "users_manage_own_alerts" ON public.alerts;
CREATE POLICY "users_manage_own_alerts"
ON public.alerts
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = alerts.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = alerts.case_id
      AND c.user_id = auth.uid()
  )
);

-- VAULT — users access vault entries for their own cases
DROP POLICY IF EXISTS "users_manage_own_vault" ON public.vault;
CREATE POLICY "users_manage_own_vault"
ON public.vault
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = vault.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = vault.case_id
      AND c.user_id = auth.uid()
  )
);

-- AUDIT_LOG — INSERT only (immutable: no UPDATE or DELETE policies)
DROP POLICY IF EXISTS "users_insert_own_audit_log" ON public.audit_log;
CREATE POLICY "users_insert_own_audit_log"
ON public.audit_log
FOR INSERT
TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = audit_log.case_id
      AND c.user_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "users_read_own_audit_log" ON public.audit_log;
CREATE POLICY "users_read_own_audit_log"
ON public.audit_log
FOR SELECT
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = audit_log.case_id
      AND c.user_id = auth.uid()
  )
);

-- SESSIONS — users access sessions for their own cases
DROP POLICY IF EXISTS "users_manage_own_sessions" ON public.sessions;
CREATE POLICY "users_manage_own_sessions"
ON public.sessions
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = sessions.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = sessions.case_id
      AND c.user_id = auth.uid()
  )
);

-- ============================================================
-- SECTION 11: COMPLETION NOTICE
-- ============================================================
DO $$
BEGIN
  RAISE NOTICE 'Unified Data Spine migration complete.';
  RAISE NOTICE 'Tables created: hearings, filings, costs, outcomes, alerts, vault, audit_log, sessions';
  RAISE NOTICE 'Tables extended: cases, documents, communications, gdpr_requests';
  RAISE NOTICE 'Triggers active: bundle_deadline (PD27A 2026), appeal_deadline (FPR r.30.4), gdpr_deadline (Art.12 UK GDPR), audit_log immutability';
END $$;
