-- ============================================================
-- COURT REPORT BUILDER — Session Continuity Protocol
-- Prompt Block 5.2 — Tool 8
-- Adds sessions table support for bundle generation checkpoints
-- ============================================================

-- Ensure sessions table exists with required columns
-- NOTE: sessions table is created in unified_data_spine migration
-- with session_id PK and case_id FK. We extend it here.
CREATE TABLE IF NOT EXISTS public.sessions (
  session_id   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id      UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  tool         TEXT NOT NULL,
  bundle_type  TEXT,
  section_index INTEGER DEFAULT 0,
  total_sections INTEGER DEFAULT 1,
  completed_content TEXT,
  created_at   TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  expires_at   TIMESTAMPTZ,
  resumed_at   TIMESTAMPTZ
);

-- Add missing columns if sessions table already exists
ALTER TABLE public.sessions
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS bundle_type TEXT,
  ADD COLUMN IF NOT EXISTS section_index INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS total_sections INTEGER DEFAULT 1,
  ADD COLUMN IF NOT EXISTS completed_content TEXT,
  ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS resumed_at TIMESTAMPTZ;

-- Index for fast lookup by user + tool
CREATE INDEX IF NOT EXISTS idx_sessions_user_tool
  ON public.sessions (user_id, tool, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_sessions_case_id_tool
  ON public.sessions (case_id, tool);

-- RLS
ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;

-- Drop old policies and create unified policy supporting both user_id and case_id access
DROP POLICY IF EXISTS "Users can manage own sessions" ON public.sessions;
DROP POLICY IF EXISTS "users_manage_own_sessions" ON public.sessions;

CREATE POLICY "users_manage_own_sessions"
  ON public.sessions
  FOR ALL
  TO authenticated
  USING (
    (user_id IS NOT NULL AND auth.uid() = user_id)
    OR
    (case_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.cases c
      WHERE c.id = sessions.case_id
        AND c.user_id = auth.uid()
    ))
  )
  WITH CHECK (
    (user_id IS NOT NULL AND auth.uid() = user_id)
    OR
    (case_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.cases c
      WHERE c.id = sessions.case_id
        AND c.user_id = auth.uid()
    ))
  );

-- Ensure vault table has required columns for court bundles
ALTER TABLE public.vault
  ADD COLUMN IF NOT EXISTS doc_id UUID REFERENCES public.documents(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS encryption_status TEXT DEFAULT 'encrypted',
  ADD COLUMN IF NOT EXISTS special_category BOOLEAN DEFAULT FALSE;

-- Ensure documents table has court_bundle doc_type support
-- (doc_type column already added in unified_data_spine migration)
-- Add frozen column if not present
ALTER TABLE public.documents
  ADD COLUMN IF NOT EXISTS frozen BOOLEAN DEFAULT FALSE;

-- Index for court bundles
CREATE INDEX IF NOT EXISTS idx_documents_court_bundle
  ON public.documents (user_id, doc_type, created_at DESC)
  WHERE doc_type = 'court_bundle';
