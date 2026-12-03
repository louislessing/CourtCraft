-- ============================================================================
-- Case Chat — per-case multi-user collaboration
--
-- Adds two tables:
--   • case_members  — who can access a case's chat (invited by email)
--   • case_messages — the chat messages for a case
-- Plus access helper functions, Row Level Security, and Realtime streaming.
--
-- Safe to run multiple times (idempotent).
-- ============================================================================

-- ─── 1. MEMBERS ──────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.case_members (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id      UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id      UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  email        TEXT NOT NULL,
  display_name TEXT,
  role         TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'member')),
  status       TEXT NOT NULL DEFAULT 'invited' CHECK (status IN ('invited', 'active')),
  invited_by   UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (case_id, email)
);

CREATE INDEX IF NOT EXISTS idx_case_members_case  ON public.case_members(case_id);
CREATE INDEX IF NOT EXISTS idx_case_members_user  ON public.case_members(user_id);
CREATE INDEX IF NOT EXISTS idx_case_members_email ON public.case_members(lower(email));

-- ─── 2. MESSAGES ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.case_messages (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id      UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  sender_id    UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  sender_email TEXT,
  sender_name  TEXT,
  body         TEXT NOT NULL CHECK (char_length(body) BETWEEN 1 AND 4000),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_case_messages_case ON public.case_messages(case_id, created_at);

-- ─── 3. ACCESS HELPERS (SECURITY DEFINER → bypass RLS internally) ─────────────
CREATE OR REPLACE FUNCTION public.is_case_owner(p_case_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cases c
    WHERE c.id = p_case_id AND c.user_id = auth.uid()
  );
$$;
REVOKE ALL ON FUNCTION public.is_case_owner(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_case_owner(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.can_access_case(p_case_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT public.is_case_owner(p_case_id)
    OR EXISTS (
      SELECT 1 FROM public.case_members m
      WHERE m.case_id = p_case_id
        AND m.status = 'active'
        AND ( m.user_id = auth.uid()
              OR lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', '')) )
    );
$$;
REVOKE ALL ON FUNCTION public.can_access_case(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_access_case(uuid) TO authenticated, service_role;

-- ─── 4. GRANTS ───────────────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.case_members  TO authenticated;
GRANT SELECT, INSERT                 ON public.case_messages TO authenticated;
GRANT ALL ON public.case_members, public.case_messages TO service_role;

-- ─── 5. ROW LEVEL SECURITY ───────────────────────────────────────────────────
ALTER TABLE public.case_members  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.case_messages ENABLE ROW LEVEL SECURITY;

-- members: anyone who can access the case sees the roster
DROP POLICY IF EXISTS case_members_select ON public.case_members;
CREATE POLICY case_members_select ON public.case_members
  FOR SELECT TO authenticated
  USING (
    public.can_access_case(case_id)
    OR lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

-- members: only the case owner can invite
DROP POLICY IF EXISTS case_members_insert ON public.case_members;
CREATE POLICY case_members_insert ON public.case_members
  FOR INSERT TO authenticated
  WITH CHECK (public.is_case_owner(case_id));

-- members: owner can update any row; an invitee can accept their own invite
DROP POLICY IF EXISTS case_members_update ON public.case_members;
CREATE POLICY case_members_update ON public.case_members
  FOR UPDATE TO authenticated
  USING (
    public.is_case_owner(case_id)
    OR lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  )
  WITH CHECK (
    public.is_case_owner(case_id)
    OR lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

-- members: only the owner can remove members
DROP POLICY IF EXISTS case_members_delete ON public.case_members;
CREATE POLICY case_members_delete ON public.case_members
  FOR DELETE TO authenticated
  USING (public.is_case_owner(case_id));

-- messages: read if you can access the case
DROP POLICY IF EXISTS case_messages_select ON public.case_messages;
CREATE POLICY case_messages_select ON public.case_messages
  FOR SELECT TO authenticated
  USING (public.can_access_case(case_id));

-- messages: send only as yourself, and only to a case you can access
DROP POLICY IF EXISTS case_messages_insert ON public.case_messages;
CREATE POLICY case_messages_insert ON public.case_messages
  FOR INSERT TO authenticated
  WITH CHECK (public.can_access_case(case_id) AND sender_id = auth.uid());

-- ─── 6. Allow members to read the shared case row (chat header needs title) ───
DROP POLICY IF EXISTS cases_select_members ON public.cases;
CREATE POLICY cases_select_members ON public.cases
  FOR SELECT TO authenticated
  USING (public.can_access_case(id));

-- ─── 7. REALTIME ─────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'case_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.case_messages;
  END IF;
END $$;
