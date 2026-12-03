-- PROMPT BLOCK 5.6 — TOOL 12: CHRONOLOGICAL TIMELINE BUILDER
-- Migration: Add chronology doc_type support and vault integration
-- Timestamp: 20260606220000

-- ── Ensure documents table supports 'chronology' doc_type ────────────────────
DO $$
BEGIN
  -- Add doc_type column if missing
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents' AND column_name = 'doc_type'
  ) THEN
    ALTER TABLE public.documents ADD COLUMN doc_type TEXT;
  END IF;

  -- Add status column if missing
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents' AND column_name = 'status'
  ) THEN
    ALTER TABLE public.documents ADD COLUMN status TEXT DEFAULT 'draft';
  END IF;

  -- Add content column if missing
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'documents' AND column_name = 'content'
  ) THEN
    ALTER TABLE public.documents ADD COLUMN content TEXT;
  END IF;
END $$;

-- ── Ensure vault table supports chronology vault_type ─────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'vault_type'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN vault_type TEXT DEFAULT 'document';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'description'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN description TEXT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'user_id'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;
END $$;

-- ── Index for chronology lookups ──────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_documents_doc_type_chronology
  ON public.documents(doc_type)
  WHERE doc_type = 'chronology';

CREATE INDEX IF NOT EXISTS idx_documents_case_id_doc_type
  ON public.documents(case_id, doc_type)
  WHERE case_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_vault_vault_type
  ON public.vault(vault_type);

-- ── Audit log: ensure tool column exists ─────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'audit_log' AND column_name = 'tool'
  ) THEN
    ALTER TABLE public.audit_log ADD COLUMN tool TEXT;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_audit_log_tool_chronology
  ON public.audit_log(tool)
  WHERE tool = 'chronological-timeline-builder';
