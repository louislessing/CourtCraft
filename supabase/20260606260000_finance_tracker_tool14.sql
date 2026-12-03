-- ============================================================
-- FINANCE TRACKER — Tool 14 (Prompt Block 6.2)
-- Extends costs table, adds costs_order_compliance,
-- form_e_sections, budget_thresholds tables.
-- All records written to costs table and audit_log.
-- Finance data feeds Court Report Builder on bundle generation.
-- ============================================================

-- ─── EXTEND COSTS TABLE ──────────────────────────────────────────────────────
-- The costs table already exists from unified_data_spine.
-- Add user_id and any missing Tool 14 fields.
ALTER TABLE public.costs
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS source_tool TEXT DEFAULT 'finance_tracker';

-- ─── COSTS ORDER COMPLIANCE TABLE ────────────────────────────────────────────
-- Tracks compliance with costs orders recorded in Outcome Tracker.
-- If balance_outstanding > 0 AND payment_deadline passed → CRITICAL alert.
CREATE TABLE IF NOT EXISTS public.costs_order_compliance (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id             UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id             UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  outcome_id          UUID REFERENCES public.outcomes(outcome_id) ON DELETE SET NULL,
  amount_ordered      DECIMAL(10,2) NOT NULL,
  amount_paid         DECIMAL(10,2) NOT NULL DEFAULT 0,
  balance_outstanding DECIMAL(10,2) GENERATED ALWAYS AS (amount_ordered - amount_paid) STORED,
  payment_deadline    DATE NOT NULL,
  notes               TEXT,
  alert_raised        BOOLEAN DEFAULT FALSE,
  created_at          TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at          TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- ─── FORM E SECTIONS TABLE ───────────────────────────────────────────────────
-- Tracks completeness of all 7 Form E sections per FPR 2010 r.9.14.
CREATE TABLE IF NOT EXISTS public.form_e_sections (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id      UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id      UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  doc_id       UUID REFERENCES public.documents(id) ON DELETE SET NULL,
  part_number  INTEGER NOT NULL CHECK (part_number BETWEEN 1 AND 7),
  part_label   TEXT NOT NULL,
  is_complete  BOOLEAN DEFAULT FALSE,
  data         JSONB DEFAULT '{}'::jsonb,
  notes        TEXT,
  flagged      BOOLEAN DEFAULT FALSE,
  flag_message TEXT,
  created_at   TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at   TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- ─── BUDGET THRESHOLDS TABLE ─────────────────────────────────────────────────
-- User-defined budget thresholds per case for MEDIUM deficit alert.
CREATE TABLE IF NOT EXISTS public.budget_thresholds (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id           UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id           UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  budget_amount     DECIMAL(10,2) NOT NULL,
  alert_raised      BOOLEAN DEFAULT FALSE,
  alert_raised_at   TIMESTAMPTZ,
  created_at        TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at        TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (case_id)
);

-- ─── INDEXES ─────────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_costs_user_id_tool14 ON public.costs(user_id);
CREATE INDEX IF NOT EXISTS idx_costs_category_tool14 ON public.costs(category);
CREATE INDEX IF NOT EXISTS idx_costs_paid_status_tool14 ON public.costs(paid_status);
CREATE INDEX IF NOT EXISTS idx_costs_order_compliance_case_id ON public.costs_order_compliance(case_id);
CREATE INDEX IF NOT EXISTS idx_costs_order_compliance_user_id ON public.costs_order_compliance(user_id);
CREATE INDEX IF NOT EXISTS idx_costs_order_compliance_deadline ON public.costs_order_compliance(payment_deadline);
CREATE INDEX IF NOT EXISTS idx_form_e_sections_case_id ON public.form_e_sections(case_id);
CREATE INDEX IF NOT EXISTS idx_form_e_sections_user_id ON public.form_e_sections(user_id);
CREATE INDEX IF NOT EXISTS idx_form_e_sections_part ON public.form_e_sections(case_id, part_number);
CREATE INDEX IF NOT EXISTS idx_budget_thresholds_case_id ON public.budget_thresholds(case_id);

-- ─── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.costs_order_compliance ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.form_e_sections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budget_thresholds ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_costs_order_compliance" ON public.costs_order_compliance;
CREATE POLICY "users_manage_own_costs_order_compliance"
ON public.costs_order_compliance
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = costs_order_compliance.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = costs_order_compliance.case_id
      AND c.user_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "users_manage_own_form_e_sections" ON public.form_e_sections;
CREATE POLICY "users_manage_own_form_e_sections"
ON public.form_e_sections
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = form_e_sections.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = form_e_sections.case_id
      AND c.user_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "users_manage_own_budget_thresholds" ON public.budget_thresholds;
CREATE POLICY "users_manage_own_budget_thresholds"
ON public.budget_thresholds
FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = budget_thresholds.case_id
      AND c.user_id = auth.uid()
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = budget_thresholds.case_id
      AND c.user_id = auth.uid()
  )
);

DO $$
BEGIN
  RAISE NOTICE 'Finance Tracker Tool 14 migration complete.';
  RAISE NOTICE 'Tables: costs (extended), costs_order_compliance, form_e_sections, budget_thresholds';
END $$;
