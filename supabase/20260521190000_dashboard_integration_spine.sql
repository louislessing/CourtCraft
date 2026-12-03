-- ============================================================
-- Dashboard Integration Spine Migration
-- Ensures all tables required by the unified integration layer
-- are present and have the correct columns.
-- Safe to run multiple times (idempotent).
-- ============================================================

-- 1. CASE OUTCOMES TABLE (used by OutcomeTrackerDrawer)
CREATE TABLE IF NOT EXISTS public.case_outcomes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    case_id UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
    outcome_type TEXT NOT NULL DEFAULT 'ongoing',
    outcome_date DATE,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- RLS for case_outcomes
ALTER TABLE public.case_outcomes ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'case_outcomes' AND policyname = 'case_outcomes_user_policy'
  ) THEN
    CREATE POLICY case_outcomes_user_policy ON public.case_outcomes
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

-- Index for fast user lookups
CREATE INDEX IF NOT EXISTS idx_case_outcomes_user_id ON public.case_outcomes(user_id);
CREATE INDEX IF NOT EXISTS idx_case_outcomes_case_id ON public.case_outcomes(case_id);

-- 2. Ensure file_uploads has all AI columns (idempotent adds)
ALTER TABLE public.file_uploads
  ADD COLUMN IF NOT EXISTS ai_summary TEXT,
  ADD COLUMN IF NOT EXISTS ai_document_type TEXT,
  ADD COLUMN IF NOT EXISTS ai_key_facts JSONB,
  ADD COLUMN IF NOT EXISTS ai_parties JSONB,
  ADD COLUMN IF NOT EXISTS ai_dates JSONB,
  ADD COLUMN IF NOT EXISTS ai_legal_significance TEXT,
  ADD COLUMN IF NOT EXISTS ai_processed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS context TEXT DEFAULT 'document-uploader',
  ADD COLUMN IF NOT EXISTS category TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS bucket_name TEXT DEFAULT 'case-files';

-- 3. Ensure court_dates has user_id column for cross-user queries
ALTER TABLE public.court_dates
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;

-- Backfill user_id from case if missing
UPDATE public.court_dates cd
SET user_id = c.user_id
FROM public.cases c
WHERE cd.case_id = c.id
  AND cd.user_id IS NULL;

-- Index for user-level court_dates queries
CREATE INDEX IF NOT EXISTS idx_court_dates_user_id ON public.court_dates(user_id);

-- 4. Ensure court_filings has all required columns
ALTER TABLE public.court_filings
  ADD COLUMN IF NOT EXISTS response_notes TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS case_number TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS notes TEXT DEFAULT '';

-- 5. Ensure documents table has content column
ALTER TABLE public.documents
  ADD COLUMN IF NOT EXISTS content TEXT,
  ADD COLUMN IF NOT EXISTS template_name TEXT,
  ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'draft';

-- 6. USER CONSENT PREFERENCES TABLE (used by GdprWidget)
CREATE TABLE IF NOT EXISTS public.user_consent_preferences (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE,
    analytics_consent BOOLEAN DEFAULT false,
    marketing_consent BOOLEAN DEFAULT false,
    functional_consent BOOLEAN DEFAULT true,
    essential_consent BOOLEAN DEFAULT true,
    cookie_consent BOOLEAN DEFAULT false,
    data_processing_consent BOOLEAN DEFAULT true,
    last_updated TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.user_consent_preferences ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'user_consent_preferences' AND policyname = 'consent_user_policy'
  ) THEN
    CREATE POLICY consent_user_policy ON public.user_consent_preferences
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_user_consent_user_id ON public.user_consent_preferences(user_id);

-- 7. AI RESPONSE RATINGS TABLE (used by CaseInsightsDrawer feedback loop)
CREATE TABLE IF NOT EXISTS public.ai_response_ratings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    session_id TEXT,
    message_index INTEGER,
    rating TEXT NOT NULL CHECK (rating IN ('helpful', 'unhelpful')),
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE public.ai_response_ratings ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'ai_response_ratings' AND policyname = 'ratings_user_policy'
  ) THEN
    CREATE POLICY ratings_user_policy ON public.ai_response_ratings
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_ai_ratings_user_id ON public.ai_response_ratings(user_id);

-- 8. Performance indexes for integration queries
CREATE INDEX IF NOT EXISTS idx_file_uploads_user_context ON public.file_uploads(user_id, context);
CREATE INDEX IF NOT EXISTS idx_timeline_events_case_id ON public.timeline_events(case_id);
CREATE INDEX IF NOT EXISTS idx_finance_entries_case_id ON public.finance_entries(case_id);
CREATE INDEX IF NOT EXISTS idx_communications_case_id ON public.communications(case_id);
CREATE INDEX IF NOT EXISTS idx_contact_logs_case_id ON public.contact_logs(case_id);
