-- ============================================================
-- Fix Missing Tables and Columns
-- 1. Add case_context table (queried by dashboard AI assistant)
-- 2. Ensure chat_messages has case_id and conversation_session_id columns
-- 3. Ensure court_dates has user_id column for dashboard queries
-- ============================================================

-- 1. CASE CONTEXT TABLE
-- Stores AI-generated case summaries and key facts per user
CREATE TABLE IF NOT EXISTS public.case_context (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL,
    context_summary TEXT DEFAULT '',
    key_facts JSONB DEFAULT '[]'::jsonb,
    last_updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_case_context_user_id ON public.case_context(user_id);
CREATE INDEX IF NOT EXISTS idx_case_context_case_id ON public.case_context(case_id);

ALTER TABLE public.case_context ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_case_context" ON public.case_context;
CREATE POLICY "users_manage_own_case_context"
    ON public.case_context
    FOR ALL
    TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

-- 2. ENSURE chat_messages HAS ALL REQUIRED COLUMNS
-- The base table exists but may be missing case_id and conversation_session_id
ALTER TABLE public.chat_messages
    ADD COLUMN IF NOT EXISTS case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL;

ALTER TABLE public.chat_messages
    ADD COLUMN IF NOT EXISTS conversation_session_id UUID REFERENCES public.conversation_sessions(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_chat_messages_case_id ON public.chat_messages(case_id);
CREATE INDEX IF NOT EXISTS idx_chat_messages_conv_session ON public.chat_messages(conversation_session_id);

-- 3. ENSURE court_dates HAS user_id COLUMN
-- Dashboard queries court_dates with .eq('user_id', user.id)
ALTER TABLE public.court_dates
    ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_court_dates_user_id ON public.court_dates(user_id);

-- 4. Updated_at trigger for case_context
CREATE OR REPLACE FUNCTION public.update_case_context_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    NEW.last_updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_case_context_updated_at ON public.case_context;
CREATE TRIGGER trg_case_context_updated_at
    BEFORE UPDATE ON public.case_context
    FOR EACH ROW
    EXECUTE FUNCTION public.update_case_context_updated_at();
