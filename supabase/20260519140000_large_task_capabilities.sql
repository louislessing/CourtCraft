-- ─── Large Task Capabilities ──────────────────────────────────────────────────
-- 1. Background task jobs (background processing + progress tracking)
CREATE TABLE IF NOT EXISTS public.agent_task_jobs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id TEXT NOT NULL,
  title TEXT NOT NULL,
  description TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'planning', 'running', 'paused', 'completed', 'failed')),
  total_steps INTEGER DEFAULT 0,
  completed_steps INTEGER DEFAULT 0,
  current_step_label TEXT,
  steps JSONB DEFAULT '[]'::jsonb,
  result TEXT,
  error TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_agent_task_jobs_session ON public.agent_task_jobs(session_id);
CREATE INDEX IF NOT EXISTS idx_agent_task_jobs_status ON public.agent_task_jobs(status);

-- 2. Persistent task memory (task state saved to Supabase)
CREATE TABLE IF NOT EXISTS public.agent_task_memory (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id TEXT NOT NULL,
  task_id UUID REFERENCES public.agent_task_jobs(id) ON DELETE CASCADE,
  memory_type TEXT NOT NULL DEFAULT 'context' CHECK (memory_type IN ('context', 'checkpoint', 'summary', 'fact')),
  key TEXT,
  content TEXT NOT NULL,
  token_estimate INTEGER DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_agent_task_memory_session ON public.agent_task_memory(session_id);
CREATE INDEX IF NOT EXISTS idx_agent_task_memory_task ON public.agent_task_memory(task_id);

-- 3. Section checkpoints (streaming with section checkpoints)
CREATE TABLE IF NOT EXISTS public.agent_section_checkpoints (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id UUID REFERENCES public.agent_task_jobs(id) ON DELETE CASCADE,
  session_id TEXT NOT NULL,
  section_index INTEGER NOT NULL,
  section_title TEXT,
  content TEXT NOT NULL,
  is_final BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_agent_section_checkpoints_task ON public.agent_section_checkpoints(task_id);
CREATE INDEX IF NOT EXISTS idx_agent_section_checkpoints_session ON public.agent_section_checkpoints(session_id);

-- RLS: service role only (admin-only tables)
ALTER TABLE public.agent_task_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.agent_task_memory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.agent_section_checkpoints ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'agent_task_jobs' AND policyname = 'service_role_all') THEN
    CREATE POLICY service_role_all ON public.agent_task_jobs FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'agent_task_memory' AND policyname = 'service_role_all') THEN
    CREATE POLICY service_role_all ON public.agent_task_memory FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'agent_section_checkpoints' AND policyname = 'service_role_all') THEN
    CREATE POLICY service_role_all ON public.agent_section_checkpoints FOR ALL TO service_role USING (true) WITH CHECK (true);
  END IF;
END $$;
