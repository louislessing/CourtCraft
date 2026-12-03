-- CourtCraft Advocate — Five Compliance Items Migration
-- Article 33 breach incident log, Articles 17/20 erasure/portability,
-- pgvector document embeddings, and supporting infrastructure
-- Timestamp: 20260529150000

-- ============================================================
-- 1. ENABLE pgvector EXTENSION
-- ============================================================
CREATE EXTENSION IF NOT EXISTS vector;

-- ============================================================
-- 2. DOCUMENT EMBEDDINGS TABLE (pgvector)
-- Stores voyage-3.5 embeddings (1024 dimensions) for semantic search
-- ============================================================
CREATE TABLE IF NOT EXISTS public.document_embeddings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  content_type TEXT NOT NULL,           -- 'case_note', 'document', 'chat_message', 'legal_knowledge'
  content_id UUID,                       -- FK to source record (nullable for knowledge base)
  content_text TEXT NOT NULL,            -- Truncated source text for reference
  embedding vector(1024) NOT NULL,       -- voyage-3.5 embedding (1024 dims)
  metadata JSONB NOT NULL DEFAULT '{}',  -- user_id, case_id, etc.
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Index for cosine similarity search (ivfflat for large datasets)
CREATE INDEX IF NOT EXISTS idx_document_embeddings_vector
  ON public.document_embeddings
  USING ivfflat (embedding vector_cosine_ops)
  WITH (lists = 100);

-- Index for metadata filtering
CREATE INDEX IF NOT EXISTS idx_document_embeddings_metadata
  ON public.document_embeddings
  USING gin (metadata);

-- Index for content type filtering
CREATE INDEX IF NOT EXISTS idx_document_embeddings_content_type
  ON public.document_embeddings (content_type);

-- RLS for document_embeddings
ALTER TABLE public.document_embeddings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "embeddings_user_own" ON public.document_embeddings;
CREATE POLICY "embeddings_user_own"
  ON public.document_embeddings
  FOR ALL
  TO authenticated
  USING (metadata->>'user_id' = auth.uid()::text)
  WITH CHECK (metadata->>'user_id' = auth.uid()::text);

-- ============================================================
-- 3. SIMILARITY SEARCH RPC FUNCTION
-- Performs cosine similarity search with optional filters
-- ============================================================
-- SECURITY NOTE (Report item 99): This function uses SECURITY INVOKER (not SECURITY DEFINER)
-- to preserve Row Level Security (RLS) checks during vector search.
-- SECURITY DEFINER would bypass RLS and allow cross-user data leakage.
-- SECURITY INVOKER ensures the function executes with the calling user's permissions,
-- so the embeddings_user_own RLS policy on document_embeddings is enforced.
-- Reference: CourtCraft_Advocate__Six_Errors_That_Block_UK_Launch report, item 99.
CREATE OR REPLACE FUNCTION public.match_document_embeddings(
  query_embedding vector(1024),
  match_threshold FLOAT DEFAULT 0.7,
  match_count INT DEFAULT 5,
  filter_content_types TEXT[] DEFAULT NULL,
  filter_user_id UUID DEFAULT NULL,
  filter_case_id UUID DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  content_type TEXT,
  content_id UUID,
  content_text TEXT,
  metadata JSONB,
  similarity FLOAT
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
BEGIN
  RETURN QUERY
  SELECT
    de.id,
    de.content_type,
    de.content_id,
    de.content_text,
    de.metadata,
    1 - (de.embedding <=> query_embedding) AS similarity
  FROM public.document_embeddings de
  WHERE
    (1 - (de.embedding <=> query_embedding)) >= match_threshold
    AND (filter_content_types IS NULL OR de.content_type = ANY(filter_content_types))
    AND (filter_user_id IS NULL OR de.metadata->>'user_id' = filter_user_id::text)
    AND (filter_case_id IS NULL OR de.metadata->>'case_id' = filter_case_id::text)
  ORDER BY de.embedding <=> query_embedding
  LIMIT match_count;
END;
$$;

-- ============================================================
-- 4. ARTICLE 33 BREACH INCIDENT LOG
-- Internal incident register — required under Article 33(5) UK GDPR
-- All breaches must be documented regardless of ICO notification requirement
-- ============================================================
CREATE TABLE IF NOT EXISTS public.breach_incident_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  incident_ref TEXT NOT NULL UNIQUE,           -- e.g. CC-BREACH-2026-123456
  detected_at TIMESTAMPTZ NOT NULL,
  reported_by TEXT NOT NULL,                   -- email or user ID of reporter
  breach_type TEXT NOT NULL,
  data_categories TEXT[] NOT NULL DEFAULT '{}',
  individuals_affected INTEGER,
  risk_level TEXT NOT NULL CHECK (risk_level IN ('Low', 'Medium', 'High', 'Critical')),
  description TEXT NOT NULL,
  remediation_steps TEXT,
  ico_notified BOOLEAN NOT NULL DEFAULT FALSE,
  ico_notification_at TIMESTAMPTZ,
  ico_reference TEXT,
  individuals_notified BOOLEAN NOT NULL DEFAULT FALSE,
  individuals_notification_at TIMESTAMPTZ,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'closed')),
  closed_at TIMESTAMPTZ,
  closed_by TEXT,
  root_cause TEXT,
  lessons_learned TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Index for status and date queries
CREATE INDEX IF NOT EXISTS idx_breach_incident_log_status
  ON public.breach_incident_log (status, created_at DESC);

-- RLS: Only service role can write; no user-level access (admin only)
ALTER TABLE public.breach_incident_log ENABLE ROW LEVEL SECURITY;

-- No user-facing policies — access via service role only
-- Admin access via SUPABASE_SERVICE_ROLE_KEY

-- ============================================================
-- 5. ARTICLE 17 ERASURE EXECUTION LOG
-- Tracks actual data deletion across all tables (not just the request)
-- Complements the existing gdpr_requests table
-- ============================================================
CREATE TABLE IF NOT EXISTS public.erasure_execution_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  gdpr_request_id UUID REFERENCES public.gdpr_requests(id) ON DELETE SET NULL,
  user_id UUID NOT NULL,                        -- Stored even after user deletion
  user_email TEXT NOT NULL,                     -- Stored for audit trail
  tables_cleared TEXT[] NOT NULL DEFAULT '{}',  -- Tables from which data was deleted
  records_deleted INTEGER NOT NULL DEFAULT 0,
  embeddings_deleted INTEGER NOT NULL DEFAULT 0,
  files_deleted INTEGER NOT NULL DEFAULT 0,
  completed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  executed_by TEXT NOT NULL DEFAULT 'system',   -- 'system', 'admin', or email
  notes TEXT
);

-- Index for audit queries
CREATE INDEX IF NOT EXISTS idx_erasure_execution_log_user
  ON public.erasure_execution_log (user_id, completed_at DESC);

-- RLS: Service role only
ALTER TABLE public.erasure_execution_log ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- 6. ARTICLE 20 DATA PORTABILITY EXPORT LOG
-- Tracks data export requests and downloads
-- ============================================================
CREATE TABLE IF NOT EXISTS public.portability_export_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  export_format TEXT NOT NULL DEFAULT 'json',   -- 'json', 'csv' (future)
  tables_exported TEXT[] NOT NULL DEFAULT '{}',
  records_exported INTEGER NOT NULL DEFAULT 0,
  file_size_bytes INTEGER,
  requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  downloaded_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ                        -- For future signed URL exports
);

-- RLS: Users can see their own export history
ALTER TABLE public.portability_export_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "portability_export_own" ON public.portability_export_log;
CREATE POLICY "portability_export_own"
  ON public.portability_export_log
  FOR ALL
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- ============================================================
-- 7. FULL ERASURE RPC FUNCTION (Article 17)
-- Deletes all user data across all tables in a single transaction
-- Called by the erasure execution API route
-- ============================================================
CREATE OR REPLACE FUNCTION public.execute_full_erasure(
  target_user_id UUID,
  requesting_admin TEXT DEFAULT 'system'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_tables_cleared TEXT[] := '{}';
  v_records_deleted INTEGER := 0;
  v_count INTEGER;
  v_user_email TEXT;
BEGIN
  -- Get user email before deletion
  SELECT email INTO v_user_email FROM auth.users WHERE id = target_user_id;

  -- Delete from each table and track counts

  DELETE FROM public.document_embeddings WHERE metadata->>'user_id' = target_user_id::text;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'document_embeddings'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.chat_messages WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'chat_messages'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.timeline_events WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'timeline_events'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.contact_logs WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'contact_logs'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.finance_entries WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'finance_entries'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.documents WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'documents'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.cases WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'cases'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.court_filings WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'court_filings'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.court_date_reminders WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'court_date_reminders'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.user_consent_preferences WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'user_consent_preferences'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.gdpr_requests WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'gdpr_requests'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.dash_audit_log WHERE user_id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'dash_audit_log'; v_records_deleted := v_records_deleted + v_count; END IF;

  DELETE FROM public.user_profiles WHERE id = target_user_id;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count > 0 THEN v_tables_cleared := v_tables_cleared || 'user_profiles'; v_records_deleted := v_records_deleted + v_count; END IF;

  -- Log the erasure execution for audit trail
  INSERT INTO public.erasure_execution_log (
    user_id, user_email, tables_cleared, records_deleted, executed_by
  ) VALUES (
    target_user_id,
    COALESCE(v_user_email, 'unknown'),
    v_tables_cleared,
    v_records_deleted,
    requesting_admin
  );

  RETURN jsonb_build_object(
    'success', true,
    'user_id', target_user_id,
    'tables_cleared', v_tables_cleared,
    'records_deleted', v_records_deleted
  );
END;
$$;

-- ============================================================
-- 8. UPDATED_AT TRIGGER FOR DOCUMENT EMBEDDINGS
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS update_document_embeddings_updated_at ON public.document_embeddings;
CREATE TRIGGER update_document_embeddings_updated_at
  BEFORE UPDATE ON public.document_embeddings
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
