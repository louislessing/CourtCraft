-- ============================================================
-- AI Conversation History Table
-- Creates the ai_conversation_history table that stores
-- individual AI message exchanges per user session
-- ============================================================

CREATE TABLE IF NOT EXISTS public.ai_conversation_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    session_id UUID REFERENCES public.conversation_sessions(id) ON DELETE SET NULL,
    case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL,
    role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'system')),
    content TEXT NOT NULL DEFAULT '',
    model TEXT,
    tokens_used INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- Indexes for common query patterns
CREATE INDEX IF NOT EXISTS idx_ai_conversation_history_user_id
    ON public.ai_conversation_history(user_id);

CREATE INDEX IF NOT EXISTS idx_ai_conversation_history_session_id
    ON public.ai_conversation_history(session_id);

CREATE INDEX IF NOT EXISTS idx_ai_conversation_history_case_id
    ON public.ai_conversation_history(case_id);

CREATE INDEX IF NOT EXISTS idx_ai_conversation_history_user_session_created
    ON public.ai_conversation_history(user_id, session_id, created_at);

-- Enable Row Level Security
ALTER TABLE public.ai_conversation_history ENABLE ROW LEVEL SECURITY;

-- RLS Policies
DROP POLICY IF EXISTS "users_manage_own_ai_conversation_history" ON public.ai_conversation_history;
CREATE POLICY "users_manage_own_ai_conversation_history"
    ON public.ai_conversation_history
    FOR ALL
    TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

-- Service role bypass (for admin/server-side operations)
DROP POLICY IF EXISTS "service_role_full_access_ai_conversation_history" ON public.ai_conversation_history;
CREATE POLICY "service_role_full_access_ai_conversation_history"
    ON public.ai_conversation_history
    FOR ALL
    TO service_role
    USING (true)
    WITH CHECK (true);

-- Updated_at trigger
CREATE OR REPLACE FUNCTION public.update_ai_conversation_history_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_ai_conversation_history_updated_at ON public.ai_conversation_history;
CREATE TRIGGER trg_ai_conversation_history_updated_at
    BEFORE UPDATE ON public.ai_conversation_history
    FOR EACH ROW
    EXECUTE FUNCTION public.update_ai_conversation_history_updated_at();
