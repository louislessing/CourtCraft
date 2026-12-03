-- ============================================================
-- TOOL 17: OUTCOME TRACKER — Migration
-- Extends existing outcomes table with user_id and compliance tracking
-- Adds compliance_requirements table for individual item tracking
-- ============================================================

-- 1. Add user_id to outcomes if not present
ALTER TABLE public.outcomes
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;

-- 2. Add source_tool tracking
ALTER TABLE public.outcomes
  ADD COLUMN IF NOT EXISTS source_tool TEXT DEFAULT 'outcome_tracker';

-- 3. Add pushed_to_case_management flag
ALTER TABLE public.outcomes
  ADD COLUMN IF NOT EXISTS pushed_to_case_management BOOLEAN DEFAULT FALSE;

-- 4. Add pushed_to_court_filing flag
ALTER TABLE public.outcomes
  ADD COLUMN IF NOT EXISTS pushed_to_court_filing BOOLEAN DEFAULT FALSE;

-- 5. Compliance requirements table — individual tracked items per outcome
CREATE TABLE IF NOT EXISTS public.compliance_requirements (
  requirement_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  outcome_id UUID NOT NULL REFERENCES public.outcomes(outcome_id) ON DELETE CASCADE,
  case_id UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  requirement_description TEXT NOT NULL,
  deadline DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'Pending' CHECK (status IN ('Pending', 'Complied', 'Non-Complied')),
  alert_7day_created BOOLEAN DEFAULT FALSE,
  alert_3day_created BOOLEAN DEFAULT FALSE,
  alert_day_created BOOLEAN DEFAULT FALSE,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- 6. Indexes
CREATE INDEX IF NOT EXISTS idx_outcomes_user_id ON public.outcomes(user_id);
CREATE INDEX IF NOT EXISTS idx_outcomes_case_id ON public.outcomes(case_id);
CREATE INDEX IF NOT EXISTS idx_outcomes_penal_notice ON public.outcomes(penal_notice) WHERE penal_notice = TRUE;
CREATE INDEX IF NOT EXISTS idx_outcomes_appeal_deadline ON public.outcomes(appeal_deadline);
CREATE INDEX IF NOT EXISTS idx_compliance_requirements_outcome_id ON public.compliance_requirements(outcome_id);
CREATE INDEX IF NOT EXISTS idx_compliance_requirements_user_id ON public.compliance_requirements(user_id);
CREATE INDEX IF NOT EXISTS idx_compliance_requirements_deadline ON public.compliance_requirements(deadline);
CREATE INDEX IF NOT EXISTS idx_compliance_requirements_status ON public.compliance_requirements(status);

-- 7. Enable RLS
ALTER TABLE public.compliance_requirements ENABLE ROW LEVEL SECURITY;

-- 8. RLS Policies for compliance_requirements
DROP POLICY IF EXISTS "users_manage_own_compliance_requirements" ON public.compliance_requirements;
CREATE POLICY "users_manage_own_compliance_requirements"
  ON public.compliance_requirements
  FOR ALL
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- 9. RLS for outcomes (add user_id policy if not exists)
DROP POLICY IF EXISTS "users_manage_own_outcomes" ON public.outcomes;
CREATE POLICY "users_manage_own_outcomes"
  ON public.outcomes
  FOR ALL
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());
