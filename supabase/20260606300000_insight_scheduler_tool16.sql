-- Tool 16: INSIGHT SCHEDULER — Prompt Block 6.4
-- Proactive intelligence delivery with 5 insight types, RAG-grounded
-- Scheduling stored in alerts table, audit_log entries per generation

-- ============================================================
-- SECTION 1: EXTEND insight_schedules with per-type preferences
-- ============================================================
ALTER TABLE public.insight_schedules
  ADD COLUMN IF NOT EXISTS notes TEXT,
  ADD COLUMN IF NOT EXISTS pre_hearing_enabled BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS weekly_summary_enabled BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS deadline_alerts_enabled BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS post_hearing_enabled BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS monthly_cost_review_enabled BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_platform_notify BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_notify BOOLEAN DEFAULT TRUE;

-- ============================================================
-- SECTION 2: DELIVERY PREFERENCES TABLE
-- User-configurable per insight type
-- ============================================================
CREATE TABLE IF NOT EXISTS public.insight_delivery_preferences (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id           UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  insight_type      TEXT NOT NULL CHECK (insight_type IN (
    'PRE_HEARING_BRIEFING',
    'WEEKLY_CASE_STATUS',
    'DEADLINE_ALERT',
    'POST_HEARING_ACTION',
    'MONTHLY_COST_REVIEW'
  )),
  enabled           BOOLEAN NOT NULL DEFAULT TRUE,
  in_platform       BOOLEAN NOT NULL DEFAULT TRUE,
  email             BOOLEAN NOT NULL DEFAULT TRUE,
  created_at        TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at        TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(user_id, insight_type)
);

CREATE INDEX IF NOT EXISTS idx_insight_delivery_prefs_user ON public.insight_delivery_preferences(user_id);

ALTER TABLE public.insight_delivery_preferences ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_delivery_prefs" ON public.insight_delivery_preferences;
CREATE POLICY "users_manage_own_delivery_prefs"
ON public.insight_delivery_preferences
FOR ALL
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- ============================================================
-- SECTION 3: EXTEND alerts table with insight_type and user_id
-- ============================================================
ALTER TABLE public.alerts
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS insight_type TEXT,
  ADD COLUMN IF NOT EXISTS insight_generated_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS insight_content JSONB,
  ADD COLUMN IF NOT EXISTS read_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_alerts_user_id ON public.alerts(user_id);
CREATE INDEX IF NOT EXISTS idx_alerts_insight_type ON public.alerts(insight_type);
CREATE INDEX IF NOT EXISTS idx_alerts_due_date ON public.alerts(due_date);

-- ============================================================
-- SECTION 4: EXTEND audit_log with insight_type for Tool 16
-- ============================================================
ALTER TABLE public.audit_log
  ADD COLUMN IF NOT EXISTS insight_type TEXT,
  ADD COLUMN IF NOT EXISTS generated_at TIMESTAMPTZ;

-- ============================================================
-- SECTION 5: SCHEDULED INSIGHT RUNS LOG
-- Tracks every scheduled insight generation per case
-- ============================================================
CREATE TABLE IF NOT EXISTS public.scheduled_insight_runs (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  case_id         UUID REFERENCES public.cases(id) ON DELETE SET NULL,
  insight_type    TEXT NOT NULL CHECK (insight_type IN (
    'PRE_HEARING_BRIEFING',
    'WEEKLY_CASE_STATUS',
    'DEADLINE_ALERT',
    'POST_HEARING_ACTION',
    'MONTHLY_COST_REVIEW'
  )),
  trigger_reason  TEXT,
  generated_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  delivered_email BOOLEAN DEFAULT FALSE,
  delivered_platform BOOLEAN DEFAULT FALSE,
  alert_id        UUID REFERENCES public.alerts(alert_id) ON DELETE SET NULL,
  content_snapshot JSONB
);

CREATE INDEX IF NOT EXISTS idx_insight_runs_user ON public.scheduled_insight_runs(user_id);
CREATE INDEX IF NOT EXISTS idx_insight_runs_case ON public.scheduled_insight_runs(case_id);
CREATE INDEX IF NOT EXISTS idx_insight_runs_type ON public.scheduled_insight_runs(insight_type);
CREATE INDEX IF NOT EXISTS idx_insight_runs_generated ON public.scheduled_insight_runs(generated_at DESC);

ALTER TABLE public.scheduled_insight_runs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_read_own_insight_runs" ON public.scheduled_insight_runs;
CREATE POLICY "users_read_own_insight_runs"
ON public.scheduled_insight_runs
FOR SELECT
TO authenticated
USING (user_id = auth.uid());

DROP POLICY IF EXISTS "service_insert_insight_runs" ON public.scheduled_insight_runs;
CREATE POLICY "service_insert_insight_runs"
ON public.scheduled_insight_runs
FOR INSERT
TO authenticated
WITH CHECK (user_id = auth.uid());

-- ============================================================
-- SECTION 6: AUTO-UPDATE updated_at for delivery_preferences
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_insight_delivery_prefs_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_insight_delivery_prefs_updated_at ON public.insight_delivery_preferences;
CREATE TRIGGER trg_insight_delivery_prefs_updated_at
BEFORE UPDATE ON public.insight_delivery_preferences
FOR EACH ROW EXECUTE FUNCTION public.update_insight_delivery_prefs_updated_at();
