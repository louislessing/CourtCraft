-- ============================================================
-- McKenzie Sessions: Add scheduling columns
-- Timestamp: 20260413140000
-- ============================================================

-- Add scheduled_date column for booking a specific date/time
ALTER TABLE public.mckenzie_sessions
  ADD COLUMN IF NOT EXISTS scheduled_date TIMESTAMPTZ;

-- Add session_notes for any pre-session notes from the client
ALTER TABLE public.mckenzie_sessions
  ADD COLUMN IF NOT EXISTS session_notes TEXT;

-- Index for user lookups
CREATE INDEX IF NOT EXISTS idx_mckenzie_sessions_user_id
  ON public.mckenzie_sessions(user_id);

CREATE INDEX IF NOT EXISTS idx_mckenzie_sessions_scheduled_date
  ON public.mckenzie_sessions(scheduled_date);

CREATE INDEX IF NOT EXISTS idx_mckenzie_sessions_status
  ON public.mckenzie_sessions(status);

-- Allow authenticated users to insert their own sessions
-- (needed for the Next.js API route path; service_role policy already covers it)
DROP POLICY IF EXISTS "Users can insert own mckenzie sessions" ON public.mckenzie_sessions;
CREATE POLICY "Users can insert own mckenzie sessions"
  ON public.mckenzie_sessions
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- Allow authenticated users to update their own pending sessions (e.g. reschedule)
DROP POLICY IF EXISTS "Users can update own pending mckenzie sessions" ON public.mckenzie_sessions;
CREATE POLICY "Users can update own pending mckenzie sessions"
  ON public.mckenzie_sessions
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id AND status = 'pending_payment')
  WITH CHECK (auth.uid() = user_id);
