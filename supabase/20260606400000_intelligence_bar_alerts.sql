-- ─────────────────────────────────────────────────────────────────────────────
-- Dashboard Intelligence Bar — Alerts Table
-- All 16 alert types across 4 priority levels
-- ─────────────────────────────────────────────────────────────────────────────

-- alerts table (primary store for all cross-tool alerts)
-- NOTE: Table may already exist from 20260606012330_unified_data_spine.sql
-- We use CREATE TABLE IF NOT EXISTS and then ALTER TABLE to add missing columns.
CREATE TABLE IF NOT EXISTS public.alerts (
  alert_id        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  case_id         TEXT,
  priority        TEXT NOT NULL DEFAULT 'MEDIUM',
  alert_type      TEXT,
  message         TEXT,
  case_number     TEXT,
  days_remaining  INTEGER,
  tool_id         TEXT,
  tool_name       TEXT,
  record_id       TEXT,
  dismissed       BOOLEAN NOT NULL DEFAULT FALSE,
  dismissed_at    TIMESTAMPTZ,
  dismissed_by    UUID,
  due_date        DATE,
  metadata        JSONB DEFAULT '{}',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Add missing columns if the table already existed with fewer columns
ALTER TABLE public.alerts
  ADD COLUMN IF NOT EXISTS user_id         UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS priority        TEXT,
  ADD COLUMN IF NOT EXISTS alert_type      TEXT,
  ADD COLUMN IF NOT EXISTS message         TEXT,
  ADD COLUMN IF NOT EXISTS case_number     TEXT,
  ADD COLUMN IF NOT EXISTS days_remaining  INTEGER,
  ADD COLUMN IF NOT EXISTS tool_id         TEXT,
  ADD COLUMN IF NOT EXISTS tool_name       TEXT,
  ADD COLUMN IF NOT EXISTS record_id       TEXT,
  ADD COLUMN IF NOT EXISTS dismissed       BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS dismissed_at    TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS dismissed_by    UUID,
  ADD COLUMN IF NOT EXISTS due_date        DATE,
  ADD COLUMN IF NOT EXISTS metadata        JSONB DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS updated_at      TIMESTAMPTZ DEFAULT NOW();

-- Ensure priority CHECK constraint is present
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
    AND table_name = 'alerts'
    AND constraint_name = 'alerts_priority_check_ib'
  ) THEN
    ALTER TABLE public.alerts
      ADD CONSTRAINT alerts_priority_check_ib
      CHECK (priority IN ('CRITICAL','HIGH','MEDIUM','LOW'));
  END IF;
END;
$$;

-- Indexes
CREATE INDEX IF NOT EXISTS idx_alerts_user_dismissed ON public.alerts(user_id, dismissed);
CREATE INDEX IF NOT EXISTS idx_alerts_priority ON public.alerts(priority);
CREATE INDEX IF NOT EXISTS idx_alerts_due_date ON public.alerts(due_date);
CREATE INDEX IF NOT EXISTS idx_alerts_alert_type ON public.alerts(alert_type);
CREATE INDEX IF NOT EXISTS idx_alerts_case_id ON public.alerts(case_id);

-- updated_at trigger
CREATE OR REPLACE FUNCTION public.set_alerts_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_alerts_updated_at ON public.alerts;
CREATE TRIGGER trg_alerts_updated_at
  BEFORE UPDATE ON public.alerts
  FOR EACH ROW EXECUTE FUNCTION public.set_alerts_updated_at();

-- RLS
ALTER TABLE public.alerts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "alerts_select_own" ON public.alerts;
CREATE POLICY "alerts_select_own" ON public.alerts
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "alerts_insert_own" ON public.alerts;
CREATE POLICY "alerts_insert_own" ON public.alerts
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "alerts_update_own" ON public.alerts;
CREATE POLICY "alerts_update_own" ON public.alerts
  FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "alerts_delete_own" ON public.alerts;
CREATE POLICY "alerts_delete_own" ON public.alerts
  FOR DELETE USING (auth.uid() = user_id);

-- tool_alert_counts view — badge counts per tool
-- Uses tool_id column (added above via ALTER TABLE if not already present)
CREATE OR REPLACE VIEW public.tool_alert_counts AS
SELECT
  user_id,
  tool_id,
  COUNT(*) FILTER (WHERE dismissed = FALSE) AS active_count,
  COUNT(*) FILTER (WHERE dismissed = FALSE AND priority = 'CRITICAL') AS critical_count,
  COUNT(*) FILTER (WHERE dismissed = FALSE AND priority = 'HIGH') AS high_count
FROM public.alerts
GROUP BY user_id, tool_id;
