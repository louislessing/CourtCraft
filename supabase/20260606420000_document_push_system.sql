-- ─────────────────────────────────────────────────────────────────────────────
-- PROMPT BLOCK 8.2 — Document Push System
-- Adds pushed_to field to file_uploads table and document_push_log table
-- ─────────────────────────────────────────────────────────────────────────────

-- 1. Add pushed_to column to file_uploads (JSONB array of tool names)
ALTER TABLE public.file_uploads
ADD COLUMN IF NOT EXISTS pushed_to JSONB DEFAULT '[]'::JSONB;

ALTER TABLE public.file_uploads
ADD COLUMN IF NOT EXISTS last_pushed_at TIMESTAMPTZ;

-- 2. Create document_push_log table for full push audit trail
CREATE TABLE IF NOT EXISTS public.document_push_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  file_upload_id UUID REFERENCES public.file_uploads(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  doc_name TEXT NOT NULL,
  doc_type TEXT,
  pushed_to JSONB NOT NULL DEFAULT '[]'::JSONB,
  push_source TEXT DEFAULT 'manual',
  case_id UUID,
  pushed_at TIMESTAMPTZ DEFAULT NOW(),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Indexes
CREATE INDEX IF NOT EXISTS idx_document_push_log_file_upload_id
  ON public.document_push_log(file_upload_id);

CREATE INDEX IF NOT EXISTS idx_document_push_log_user_id
  ON public.document_push_log(user_id);

CREATE INDEX IF NOT EXISTS idx_document_push_log_pushed_at
  ON public.document_push_log(pushed_at DESC);

CREATE INDEX IF NOT EXISTS idx_file_uploads_pushed_to
  ON public.file_uploads USING GIN(pushed_to);

-- 4. Enable RLS
ALTER TABLE public.document_push_log ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies
DROP POLICY IF EXISTS "users_manage_own_document_push_log" ON public.document_push_log;
CREATE POLICY "users_manage_own_document_push_log"
ON public.document_push_log
FOR ALL
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());
