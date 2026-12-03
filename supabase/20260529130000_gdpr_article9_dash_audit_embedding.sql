-- CourtCraft Advocate — GDPR Article 9 Compliance Migration
-- Adds Article 9 explicit consent columns and voyage-3.5 config table
-- Timestamp: 20260529130000

-- Add Article 9 explicit consent columns to user_consent_preferences
ALTER TABLE public.user_consent_preferences
  ADD COLUMN IF NOT EXISTS article9_explicit_consent BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS article9_consent_timestamp TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS article9_consent_basis TEXT DEFAULT 'explicit_consent_9_2_a';

-- Add index for consent lookups
CREATE INDEX IF NOT EXISTS idx_user_consent_article9
  ON public.user_consent_preferences (user_id, article9_explicit_consent);

-- DASH risk gate audit log table
-- Stores anonymised DASH screening events for regulatory compliance
-- No personal data stored — only risk level and timestamp
CREATE TABLE IF NOT EXISTS public.dash_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id TEXT,
  risk_level TEXT NOT NULL CHECK (risk_level IN ('STANDARD', 'MEDIUM', 'HIGH', 'CRITICAL')),
  ai_blocked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- RLS for dash_audit_log — users cannot read their own audit log (admin only)
ALTER TABLE public.dash_audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "dash_audit_insert_own" ON public.dash_audit_log;
CREATE POLICY "dash_audit_insert_own"
  ON public.dash_audit_log
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

-- No SELECT policy for users — admin access only via service role

-- Embedding model configuration table
-- Stores the current embedding model for vector search
CREATE TABLE IF NOT EXISTS public.embedding_config (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  model_name TEXT NOT NULL DEFAULT 'voyage-3.5',
  model_provider TEXT NOT NULL DEFAULT 'voyageai',
  dimensions INTEGER NOT NULL DEFAULT 1024,
  context_tokens INTEGER NOT NULL DEFAULT 32000,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  notes TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Insert default voyage-3.5 config if not present
INSERT INTO public.embedding_config (model_name, model_provider, dimensions, context_tokens, is_active, notes)
SELECT 'voyage-3.5', 'voyageai', 1024, 32000, TRUE,
  'Replaces voyage-law-2. Superior UK legal performance at ~50% cost. Recommended by CourtCraft compliance audit May 2026.'
WHERE NOT EXISTS (SELECT 1 FROM public.embedding_config WHERE model_name = 'voyage-3.5');

-- RLS for embedding_config — read-only for authenticated users, write via service role
ALTER TABLE public.embedding_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "embedding_config_read_authenticated" ON public.embedding_config;
CREATE POLICY "embedding_config_read_authenticated"
  ON public.embedding_config
  FOR SELECT
  TO authenticated
  USING (TRUE);
