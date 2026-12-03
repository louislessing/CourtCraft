-- ═══════════════════════════════════════════════════════════════════════════
-- PROMPT BLOCK 7.1 — SESSION CONTINUITY PROTOCOL
-- Zero Truncation Guarantee for court document generation
-- ═══════════════════════════════════════════════════════════════════════════

-- Extend sessions table with user_id and record_id for vault linkage
ALTER TABLE public.sessions
  ADD COLUMN IF NOT EXISTS user_id UUID,
  ADD COLUMN IF NOT EXISTS record_id UUID;

-- Index for fast lookup by user + case + completed status
CREATE INDEX IF NOT EXISTS idx_sessions_user_case_completed
  ON public.sessions(user_id, case_id, completed);

CREATE INDEX IF NOT EXISTS idx_sessions_created_at
  ON public.sessions(created_at DESC);

-- Enable RLS (idempotent)
ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;

-- RLS Policies
DROP POLICY IF EXISTS "users_manage_own_sessions" ON public.sessions;
CREATE POLICY "users_manage_own_sessions"
  ON public.sessions
  FOR ALL
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());
