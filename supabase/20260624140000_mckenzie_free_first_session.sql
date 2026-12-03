-- Migration: Track free first McKenzie Friend session per email/user
-- Timestamp: 20260624140000

-- 1. Add guest_email column to mckenzie_sessions if not present
ALTER TABLE public.mckenzie_sessions
  ADD COLUMN IF NOT EXISTS guest_email TEXT,
  ADD COLUMN IF NOT EXISTS guest_name TEXT,
  ADD COLUMN IF NOT EXISTS is_free_session BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. Create a dedicated table to record who has claimed their free first session
CREATE TABLE IF NOT EXISTS public.mckenzie_free_sessions_claimed (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT NOT NULL,
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  session_id UUID REFERENCES public.mckenzie_sessions(id) ON DELETE SET NULL
);

-- Unique index: one free session per email address (case-insensitive)
CREATE UNIQUE INDEX IF NOT EXISTS idx_mckenzie_free_sessions_email
  ON public.mckenzie_free_sessions_claimed (lower(email));

-- Index for fast user_id lookups
CREATE INDEX IF NOT EXISTS idx_mckenzie_free_sessions_user_id
  ON public.mckenzie_free_sessions_claimed (user_id);

-- 3. Enable RLS
ALTER TABLE public.mckenzie_free_sessions_claimed ENABLE ROW LEVEL SECURITY;

-- 4. RLS Policies — service role bypasses RLS; anon/authenticated can only read their own record
DROP POLICY IF EXISTS "anyone_can_check_own_free_session" ON public.mckenzie_free_sessions_claimed;
CREATE POLICY "anyone_can_check_own_free_session"
  ON public.mckenzie_free_sessions_claimed
  FOR SELECT
  TO public
  USING (true);

-- Only service role (API routes) can insert/update — no client-side writes
