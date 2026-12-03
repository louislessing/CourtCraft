-- ============================================================
-- LIVE CHAT SESSIONS — Prompt Block 4.6 Rule 5
-- Audit log entry per session: case_id, tool='live_chat',
-- session_start, session_end, topics_covered
-- No personal data retained beyond active session.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.live_chat_sessions (
  session_id      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id         UUID REFERENCES public.cases(id) ON DELETE SET NULL,
  user_id         UUID NOT NULL,
  tool            TEXT NOT NULL DEFAULT 'live_chat',
  session_start   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  session_end     TIMESTAMPTZ,
  topics_covered  TEXT[] DEFAULT '{}'::TEXT[],
  message_count   INTEGER DEFAULT 0,
  safety_escalation_triggered BOOLEAN DEFAULT FALSE,
  created_at      TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- RLS
ALTER TABLE public.live_chat_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_insert_own_live_chat_sessions" ON public.live_chat_sessions;
CREATE POLICY "users_insert_own_live_chat_sessions"
ON public.live_chat_sessions
FOR INSERT
TO authenticated
WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "users_read_own_live_chat_sessions" ON public.live_chat_sessions;
CREATE POLICY "users_read_own_live_chat_sessions"
ON public.live_chat_sessions
FOR SELECT
TO authenticated
USING (user_id = auth.uid());

DROP POLICY IF EXISTS "users_update_own_live_chat_sessions" ON public.live_chat_sessions;
CREATE POLICY "users_update_own_live_chat_sessions"
ON public.live_chat_sessions
FOR UPDATE
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- Index for efficient lookup
CREATE INDEX IF NOT EXISTS idx_live_chat_sessions_user_id ON public.live_chat_sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_live_chat_sessions_case_id ON public.live_chat_sessions(case_id);
CREATE INDEX IF NOT EXISTS idx_live_chat_sessions_start ON public.live_chat_sessions(session_start);
