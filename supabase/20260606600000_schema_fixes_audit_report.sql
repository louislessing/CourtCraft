-- ============================================================
-- SCHEMA FIXES — Audit Report Errors 3, 13-16, 17, 35-37
-- Fixes:
--   Error 3/35: audit_log.case_id NOT NULL → nullable
--   Error 35: alerts.case_id NOT NULL → nullable (drop FK constraint)
--   Error 36: sessions.case_id NOT NULL → nullable
--   Error 37: vault.case_id NOT NULL → nullable
--   Error 17: alerts.case_id type conflict — ensure TEXT column exists
--   Errors 13/14: Create deadline_items table (missing)
--   Errors 15/16: Create case_parties table (missing)
-- ============================================================

-- ─── ERROR 3 / 35: Make audit_log.case_id nullable ───────────────────────────
-- Drop the NOT NULL constraint and FK so system-level audit entries work
DO $$
BEGIN
  -- Drop the FK constraint if it exists
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'audit_log'
      AND constraint_name = 'audit_log_case_id_fkey'
  ) THEN
    ALTER TABLE public.audit_log DROP CONSTRAINT audit_log_case_id_fkey;
  END IF;

  -- Make case_id nullable
  ALTER TABLE public.audit_log ALTER COLUMN case_id DROP NOT NULL;

  -- Re-add FK as nullable (ON DELETE SET NULL)
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'audit_log'
      AND constraint_name = 'audit_log_case_id_fkey_nullable'
  ) THEN
    ALTER TABLE public.audit_log
      ADD CONSTRAINT audit_log_case_id_fkey_nullable
      FOREIGN KEY (case_id) REFERENCES public.cases(id) ON DELETE SET NULL;
  END IF;
END $$;

-- ─── ERROR 35: Make alerts.case_id nullable ───────────────────────────────────
-- The unified_data_spine defined case_id UUID NOT NULL.
-- The intelligence_bar_alerts migration defined it as TEXT.
-- Resolution: ensure case_id is nullable TEXT (drop UUID FK if present).
DO $$
BEGIN
  -- Drop NOT NULL constraint on alerts.case_id if it exists
  BEGIN
    ALTER TABLE public.alerts ALTER COLUMN case_id DROP NOT NULL;
  EXCEPTION WHEN OTHERS THEN
    NULL; -- already nullable
  END;

  -- Drop UUID FK constraint if it exists (from unified_data_spine)
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'alerts'
      AND constraint_name = 'alerts_case_id_fkey'
  ) THEN
    ALTER TABLE public.alerts DROP CONSTRAINT alerts_case_id_fkey;
  END IF;
END $$;

-- ─── ERROR 36: Make sessions.case_id nullable ────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'sessions'
      AND constraint_name = 'sessions_case_id_fkey'
  ) THEN
    ALTER TABLE public.sessions DROP CONSTRAINT sessions_case_id_fkey;
  END IF;

  ALTER TABLE public.sessions ALTER COLUMN case_id DROP NOT NULL;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'sessions'
      AND constraint_name = 'sessions_case_id_fkey_nullable'
  ) THEN
    ALTER TABLE public.sessions
      ADD CONSTRAINT sessions_case_id_fkey_nullable
      FOREIGN KEY (case_id) REFERENCES public.cases(id) ON DELETE SET NULL;
  END IF;
END $$;

-- ─── ERROR 37: Make vault.case_id nullable ───────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'vault'
      AND constraint_name = 'vault_case_id_fkey'
  ) THEN
    ALTER TABLE public.vault DROP CONSTRAINT vault_case_id_fkey;
  END IF;

  ALTER TABLE public.vault ALTER COLUMN case_id DROP NOT NULL;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_schema = 'public'
      AND table_name = 'vault'
      AND constraint_name = 'vault_case_id_fkey_nullable'
  ) THEN
    ALTER TABLE public.vault
      ADD CONSTRAINT vault_case_id_fkey_nullable
      FOREIGN KEY (case_id) REFERENCES public.cases(id) ON DELETE SET NULL;
  END IF;
END $$;

-- ─── ERRORS 13/14: Create deadline_items table ───────────────────────────────
-- Referenced by CaseInsightsDrawer and SchedulerDrawer but never created.
CREATE TABLE IF NOT EXISTS public.deadline_items (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id       UUID REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id       UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  title         TEXT NOT NULL,
  description   TEXT,
  deadline_date DATE NOT NULL,
  deadline_type TEXT DEFAULT 'general',
  status        TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'overdue', 'dismissed')),
  priority      TEXT DEFAULT 'MEDIUM' CHECK (priority IN ('CRITICAL', 'HIGH', 'MEDIUM', 'LOW')),
  source_tool   TEXT,
  notes         TEXT,
  created_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- Ensure user_id column exists (in case table was partially created without it)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'user_id'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;
END $$;

-- Ensure case_id column exists (in case table was partially created without it)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'case_id'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN case_id UUID REFERENCES public.cases(id) ON DELETE CASCADE;
  END IF;
END $$;

-- Ensure deadline_date column exists (in case table was partially created without it)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'deadline_date'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN deadline_date DATE;
  END IF;
END $$;

-- Ensure title column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'title'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN title TEXT;
  END IF;
END $$;

-- Ensure description column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'description'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN description TEXT;
  END IF;
END $$;

-- Ensure deadline_type column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'deadline_type'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN deadline_type TEXT DEFAULT 'general';
  END IF;
END $$;

-- Ensure status column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'status'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN status TEXT DEFAULT 'pending';
  END IF;
END $$;

-- Ensure priority column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'priority'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN priority TEXT DEFAULT 'MEDIUM';
  END IF;
END $$;

-- Ensure source_tool column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'source_tool'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN source_tool TEXT;
  END IF;
END $$;

-- Ensure notes column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'notes'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN notes TEXT;
  END IF;
END $$;

-- Ensure created_at column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'created_at'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP;
  END IF;
END $$;

-- Ensure updated_at column exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'deadline_items'
      AND column_name = 'updated_at'
  ) THEN
    ALTER TABLE public.deadline_items
      ADD COLUMN updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP;
  END IF;
END $$;

ALTER TABLE public.deadline_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_deadline_items" ON public.deadline_items;
CREATE POLICY "users_manage_own_deadline_items" ON public.deadline_items
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE INDEX IF NOT EXISTS idx_deadline_items_case_id ON public.deadline_items(case_id);
CREATE INDEX IF NOT EXISTS idx_deadline_items_user_id ON public.deadline_items(user_id);
CREATE INDEX IF NOT EXISTS idx_deadline_items_deadline_date ON public.deadline_items(deadline_date);

-- ─── ERRORS 15/16: Create case_parties table ─────────────────────────────────
-- Referenced by CaseManagementDrawer and CaseInsightsDrawer but never created.
CREATE TABLE IF NOT EXISTS public.case_parties (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id       UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id       UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  party_type    TEXT NOT NULL CHECK (party_type IN ('applicant', 'respondent', 'child', 'solicitor', 'barrister', 'cafcass', 'expert', 'other')),
  full_name     TEXT NOT NULL,
  role          TEXT,
  email         TEXT,
  phone         TEXT,
  address       TEXT,
  solicitor_name TEXT,
  solicitor_firm TEXT,
  solicitor_email TEXT,
  notes         TEXT,
  created_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at    TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- Ensure user_id column exists on case_parties (defensive)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'case_parties'
      AND column_name = 'user_id'
  ) THEN
    ALTER TABLE public.case_parties
      ADD COLUMN user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;
END $$;

ALTER TABLE public.case_parties ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_case_parties" ON public.case_parties;
CREATE POLICY "users_manage_own_case_parties" ON public.case_parties
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE INDEX IF NOT EXISTS idx_case_parties_case_id ON public.case_parties(case_id);
CREATE INDEX IF NOT EXISTS idx_case_parties_user_id ON public.case_parties(user_id);

-- ─── Add event_title alias to timeline_events (Error 11 — schema ambiguity) ──
-- timeline_events uses 'title' column. Add event_title as generated column alias
-- so both column names work without breaking existing queries.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'timeline_events'
      AND column_name = 'event_title'
  ) THEN
    ALTER TABLE public.timeline_events ADD COLUMN event_title TEXT GENERATED ALWAYS AS (title) STORED;
  END IF;
END $$;
