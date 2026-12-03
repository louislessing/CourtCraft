-- ============================================================
-- McKenzie Sessions: Add session_type column
-- Timestamp: 20260415020000
-- ============================================================

-- Add session_type column to distinguish Standard, Document Review, Urgent, Statement Drafting
ALTER TABLE public.mckenzie_sessions
  ADD COLUMN IF NOT EXISTS session_type TEXT NOT NULL DEFAULT 'standard'
  CHECK (session_type IN ('standard', 'document_review', 'urgent', 'statement_drafting'));

-- Index for filtering by session type
CREATE INDEX IF NOT EXISTS idx_mckenzie_sessions_session_type
  ON public.mckenzie_sessions(session_type);

-- Update existing rows that have no session_type to 'standard'
UPDATE public.mckenzie_sessions
SET session_type = 'standard'
WHERE session_type IS NULL OR session_type = '';
