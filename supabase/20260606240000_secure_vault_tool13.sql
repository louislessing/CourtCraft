-- PROMPT BLOCK 6.1 — TOOL 13: SECURE VAULT
-- Migration: Full Secure Vault schema with GDPR compliance, Article 9 flags,
-- immutable access_log, frozen documents, version control, and portability export
-- Timestamp: 20260606240000

-- ── Ensure vault table has all required Tool 13 fields ────────────────────────
DO $$
BEGIN
  -- vault_id already exists as primary key (vault_id UUID)
  -- case_id already exists
  -- doc_id already exists
  -- stored_at already exists
  -- encryption_status already exists
  -- special_category already exists
  -- access_log already exists

  -- Add doc_name column
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'doc_name'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN doc_name TEXT;
  END IF;

  -- Add doc_type column
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'doc_type'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN doc_type TEXT;
  END IF;

  -- Add frozen column (all vault docs are frozen=TRUE)
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'frozen'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN frozen BOOLEAN NOT NULL DEFAULT TRUE;
  END IF;

  -- Add version column for version control
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'version'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN version INTEGER NOT NULL DEFAULT 1;
  END IF;

  -- Add previous_vault_id for version chain
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'previous_vault_id'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN previous_vault_id UUID REFERENCES public.vault(vault_id) ON DELETE SET NULL;
  END IF;

  -- Add source_tool to track which tool deposited the document
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'source_tool'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN source_tool TEXT;
  END IF;

  -- Add file_upload_id to link to file_uploads table
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'file_upload_id'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN file_upload_id UUID REFERENCES public.file_uploads(id) ON DELETE SET NULL;
  END IF;

  -- Add gdpr_erased flag (for Article 17 erasure — audit trail preserved)
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'gdpr_erased'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN gdpr_erased BOOLEAN NOT NULL DEFAULT FALSE;
  END IF;

  -- Add gdpr_erased_at timestamp
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'gdpr_erased_at'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN gdpr_erased_at TIMESTAMPTZ;
  END IF;

  -- Ensure user_id exists (added in tool12 migration, guard here)
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'user_id'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;

  -- Ensure description exists (added in tool12 migration, guard here)
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'vault' AND column_name = 'description'
  ) THEN
    ALTER TABLE public.vault ADD COLUMN description TEXT;
  END IF;
END $$;

-- ── Set all existing vault records to frozen=TRUE ─────────────────────────────
UPDATE public.vault SET frozen = TRUE WHERE frozen IS DISTINCT FROM TRUE;

-- ── Indexes for Vault Tool 13 ─────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_vault_case_id_tool13
  ON public.vault(case_id);

CREATE INDEX IF NOT EXISTS idx_vault_user_id_tool13
  ON public.vault(user_id);

CREATE INDEX IF NOT EXISTS idx_vault_special_category
  ON public.vault(special_category)
  WHERE special_category = TRUE;

CREATE INDEX IF NOT EXISTS idx_vault_source_tool
  ON public.vault(source_tool);

CREATE INDEX IF NOT EXISTS idx_vault_doc_type_tool13
  ON public.vault(doc_type);

CREATE INDEX IF NOT EXISTS idx_vault_file_upload_id
  ON public.vault(file_upload_id);

-- ── GDPR Portability Export Log ───────────────────────────────────────────────
-- Tracks every Article 20 portability export request
CREATE TABLE IF NOT EXISTS public.vault_portability_exports (
  export_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id         UUID NOT NULL REFERENCES public.cases(id) ON DELETE RESTRICT,
  user_id         UUID NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  requested_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  completed_at    TIMESTAMPTZ,
  doc_count       INTEGER DEFAULT 0,
  manifest        JSONB DEFAULT '[]'::JSONB,
  status          TEXT NOT NULL DEFAULT 'pending'
);

CREATE INDEX IF NOT EXISTS idx_vault_portability_case_id
  ON public.vault_portability_exports(case_id);

CREATE INDEX IF NOT EXISTS idx_vault_portability_user_id
  ON public.vault_portability_exports(user_id);

-- ── Ensure audit_log has all required columns ─────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'audit_log' AND column_name = 'tool'
  ) THEN
    ALTER TABLE public.audit_log ADD COLUMN tool TEXT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'audit_log' AND column_name = 'record_id'
  ) THEN
    ALTER TABLE public.audit_log ADD COLUMN record_id UUID;
  END IF;
END $$;

-- ── RLS: Vault — authenticated case owner only ────────────────────────────────
ALTER TABLE public.vault ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS vault_select_owner ON public.vault;
CREATE POLICY vault_select_owner ON public.vault
  FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS vault_insert_owner ON public.vault;
CREATE POLICY vault_insert_owner ON public.vault
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

-- No UPDATE or DELETE policies — vault records are immutable (frozen=TRUE)
-- GDPR erasure is handled via the gdpr_erased flag only, not physical deletion

-- ── RLS: Portability exports ──────────────────────────────────────────────────
ALTER TABLE public.vault_portability_exports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS vault_portability_select_owner ON public.vault_portability_exports;
CREATE POLICY vault_portability_select_owner ON public.vault_portability_exports
  FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS vault_portability_insert_owner ON public.vault_portability_exports;
CREATE POLICY vault_portability_insert_owner ON public.vault_portability_exports
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

-- ── Audit log index for vault operations ─────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_audit_log_tool_vault
  ON public.audit_log(tool)
  WHERE tool = 'secure-vault';
