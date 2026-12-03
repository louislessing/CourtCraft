-- Migration: Add missing tables and fix schema gaps identified in second audit report
-- Timestamp: 20260607000000

-- ── 1. Add user_id to hearings table (SCHEMA-2 / MEDIUM-12) ─────────────────
ALTER TABLE public.hearings ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL;

-- Create index for user_id lookups on hearings
CREATE INDEX IF NOT EXISTS idx_hearings_user_id ON public.hearings(user_id);

-- ── 2. compliance_requirements table (SCHEMA-4) ──────────────────────────────
CREATE TABLE IF NOT EXISTS public.compliance_requirements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  outcome_id UUID REFERENCES public.outcomes(outcome_id) ON DELETE CASCADE,
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  requirement_description TEXT NOT NULL,
  deadline DATE,
  status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'complied', 'breached', 'varied')),
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.compliance_requirements ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'compliance_requirements' AND policyname = 'users_manage_own_compliance_requirements'
  ) THEN
    CREATE POLICY users_manage_own_compliance_requirements ON public.compliance_requirements
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_compliance_requirements_case_id ON public.compliance_requirements(case_id);
CREATE INDEX IF NOT EXISTS idx_compliance_requirements_user_id ON public.compliance_requirements(user_id);

-- ── 3. budget_thresholds table (SCHEMA-5) ────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.budget_thresholds (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  budget_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  alert_raised BOOLEAN DEFAULT FALSE,
  alert_raised_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.budget_thresholds ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'budget_thresholds' AND policyname = 'users_manage_own_budget_thresholds'
  ) THEN
    CREATE POLICY users_manage_own_budget_thresholds ON public.budget_thresholds
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_budget_thresholds_case_id ON public.budget_thresholds(case_id);

-- ── 4. form_e_sections table (SCHEMA-6) ──────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.form_e_sections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  section_name TEXT NOT NULL,
  section_number TEXT,
  content JSONB DEFAULT '{}',
  status TEXT DEFAULT 'draft' CHECK (status IN ('draft', 'complete', 'reviewed')),
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.form_e_sections ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'form_e_sections' AND policyname = 'users_manage_own_form_e_sections'
  ) THEN
    CREATE POLICY users_manage_own_form_e_sections ON public.form_e_sections
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_form_e_sections_case_id ON public.form_e_sections(case_id);

-- ── 5. costs_order_compliance table (SCHEMA-7) ───────────────────────────────
CREATE TABLE IF NOT EXISTS public.costs_order_compliance (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  order_date DATE,
  order_amount NUMERIC(12,2),
  paying_party TEXT,
  receiving_party TEXT,
  deadline DATE,
  status TEXT DEFAULT 'outstanding' CHECK (status IN ('outstanding', 'paid', 'disputed', 'varied')),
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.costs_order_compliance ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'costs_order_compliance' AND policyname = 'users_manage_own_costs_order_compliance'
  ) THEN
    CREATE POLICY users_manage_own_costs_order_compliance ON public.costs_order_compliance
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_costs_order_compliance_case_id ON public.costs_order_compliance(case_id);

-- ── 6. vault_portability_exports table (SCHEMA-8) ────────────────────────────
CREATE TABLE IF NOT EXISTS public.vault_portability_exports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL,
  export_format TEXT DEFAULT 'zip' CHECK (export_format IN ('zip', 'pdf', 'json')),
  file_count INTEGER DEFAULT 0,
  export_size_bytes BIGINT DEFAULT 0,
  storage_path TEXT,
  gdpr_article TEXT DEFAULT 'Article 20 — Right to Data Portability',
  requested_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  completed_at TIMESTAMPTZ,
  status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'completed', 'failed'))
);

ALTER TABLE public.vault_portability_exports ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'vault_portability_exports' AND policyname = 'users_manage_own_vault_portability_exports'
  ) THEN
    CREATE POLICY users_manage_own_vault_portability_exports ON public.vault_portability_exports
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_vault_portability_exports_user_id ON public.vault_portability_exports(user_id);

-- ── 7. scheduled_insight_runs table (SCHEMA-9) ───────────────────────────────
CREATE TABLE IF NOT EXISTS public.scheduled_insight_runs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL,
  schedule_id UUID,
  insight_type TEXT NOT NULL,
  status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'running', 'completed', 'failed')),
  result_summary TEXT,
  result_content TEXT,
  triggered_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  completed_at TIMESTAMPTZ,
  error_message TEXT
);

ALTER TABLE public.scheduled_insight_runs ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'scheduled_insight_runs' AND policyname = 'users_manage_own_scheduled_insight_runs'
  ) THEN
    CREATE POLICY users_manage_own_scheduled_insight_runs ON public.scheduled_insight_runs
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_scheduled_insight_runs_user_id ON public.scheduled_insight_runs(user_id);
CREATE INDEX IF NOT EXISTS idx_scheduled_insight_runs_case_id ON public.scheduled_insight_runs(case_id);

-- ── 8. insight_delivery_preferences table (SCHEMA-10) ────────────────────────
CREATE TABLE IF NOT EXISTS public.insight_delivery_preferences (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  delivery_method TEXT DEFAULT 'in_app' CHECK (delivery_method IN ('in_app', 'email', 'both')),
  email_address TEXT,
  frequency TEXT DEFAULT 'weekly' CHECK (frequency IN ('daily', 'weekly', 'monthly', 'on_trigger')),
  enabled BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (user_id)
);

ALTER TABLE public.insight_delivery_preferences ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'insight_delivery_preferences' AND policyname = 'users_manage_own_insight_delivery_preferences'
  ) THEN
    CREATE POLICY users_manage_own_insight_delivery_preferences ON public.insight_delivery_preferences
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

-- ── 9. Add filing_id column to court_filings if missing (SCHEMA-3) ───────────
-- court_filings uses 'id' as PK; add filing_id as alias for backward compat
ALTER TABLE public.court_filings ADD COLUMN IF NOT EXISTS filing_id UUID DEFAULT gen_random_uuid();

-- Backfill filing_id from id for existing rows
UPDATE public.court_filings SET filing_id = id WHERE filing_id IS NULL;

-- Create unique index on filing_id
CREATE UNIQUE INDEX IF NOT EXISTS idx_court_filings_filing_id ON public.court_filings(filing_id);
