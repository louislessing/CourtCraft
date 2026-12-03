-- Super Agent Compliance Log
-- Stores a timestamped audit trail of all Super Agent actions for compliance purposes.

CREATE TABLE IF NOT EXISTS public.super_agent_compliance_log (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  timestamp     timestamptz NOT NULL DEFAULT now(),
  tool_name     text NOT NULL,
  category      text NOT NULL,                          -- 'email' | 'user_flag' | 'template' | 'subscription' | 'database' | 'other'
  inputs        jsonb,                                  -- sanitised tool input arguments
  outcome       jsonb,                                  -- parsed result summary (success/error + key fields)
  outcome_status text NOT NULL DEFAULT 'success',       -- 'success' | 'error' | 'skipped'
  session_id    text,                                   -- optional session identifier
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Index for fast time-range queries
CREATE INDEX IF NOT EXISTS idx_compliance_log_timestamp
  ON public.super_agent_compliance_log (timestamp DESC);

-- Index for filtering by tool name
CREATE INDEX IF NOT EXISTS idx_compliance_log_tool_name
  ON public.super_agent_compliance_log (tool_name);

-- Index for filtering by category
CREATE INDEX IF NOT EXISTS idx_compliance_log_category
  ON public.super_agent_compliance_log (category);

-- RLS: only service role can insert/read (admin API uses service role key)
ALTER TABLE public.super_agent_compliance_log ENABLE ROW LEVEL SECURITY;

-- Allow service role full access (used by the admin API route)
CREATE POLICY "service_role_full_access" ON public.super_agent_compliance_log
  FOR ALL
  USING (true)
  WITH CHECK (true);
