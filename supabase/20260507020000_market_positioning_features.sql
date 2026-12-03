-- Market Positioning Features Migration
-- 1. case_outcomes — outcome tracking per case
-- 2. ai_response_ratings — thumbs up/down on AI responses

-- ── 1. case_outcomes table ────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.case_outcomes (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  case_id       UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  outcome_type  TEXT NOT NULL CHECK (outcome_type IN ('won', 'lost', 'settled', 'ongoing', 'withdrawn')),
  outcome_date  DATE,
  notes         TEXT,
  created_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_case_outcomes_user_id ON public.case_outcomes(user_id);
CREATE INDEX IF NOT EXISTS idx_case_outcomes_case_id ON public.case_outcomes(case_id);

ALTER TABLE public.case_outcomes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_case_outcomes" ON public.case_outcomes;
CREATE POLICY "users_manage_own_case_outcomes"
  ON public.case_outcomes FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- ── 2. ai_response_ratings table ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.ai_response_ratings (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id   TEXT,
  message_index INTEGER,
  rating       TEXT NOT NULL CHECK (rating IN ('helpful', 'unhelpful')),
  context      TEXT,
  created_at   TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_ai_response_ratings_user_id ON public.ai_response_ratings(user_id);
CREATE INDEX IF NOT EXISTS idx_ai_response_ratings_created_at ON public.ai_response_ratings(created_at);

ALTER TABLE public.ai_response_ratings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_ai_response_ratings" ON public.ai_response_ratings;
CREATE POLICY "users_manage_own_ai_response_ratings"
  ON public.ai_response_ratings FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Allow aggregate reads for insights (users can read their own ratings)
DROP POLICY IF EXISTS "users_read_own_ai_response_ratings" ON public.ai_response_ratings;
