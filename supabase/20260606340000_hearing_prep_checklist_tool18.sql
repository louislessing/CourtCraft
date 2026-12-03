-- Tool 18: Hearing Preparation Checklist
-- PD12J 2026 compliant checklists: FHDRA (15 items), DRA (15 items), Final Hearing (21 items)
-- Auto-generated on hearing creation, linked to hearing_id
-- Per-item tracking: completed, completed_by, completed_date, notes
-- CRITICAL alerts to Dashboard Intelligence Bar within 5 working days of hearing

-- ── hearing_prep_checklists table ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.hearing_prep_checklists (
  checklist_id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  hearing_id      text NOT NULL,
  case_id         uuid REFERENCES public.cases(id) ON DELETE SET NULL,
  hearing_type    text NOT NULL CHECK (hearing_type IN ('FHDRA', 'DRA', 'Final Hearing')),
  hearing_date    date,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, hearing_id)
);

-- ── hearing_prep_checklist_items table ───────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.hearing_prep_checklist_items (
  item_id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  checklist_id      uuid NOT NULL REFERENCES public.hearing_prep_checklists(checklist_id) ON DELETE CASCADE,
  user_id           uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  item_number       integer NOT NULL,
  item_label        text NOT NULL,
  completed         boolean NOT NULL DEFAULT false,
  completed_by      text,
  completed_date    timestamptz,
  notes             text,
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),
  UNIQUE (checklist_id, item_number)
);

-- ── Indexes ───────────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_hpc_user_id
  ON public.hearing_prep_checklists (user_id);

CREATE INDEX IF NOT EXISTS idx_hpc_hearing_id
  ON public.hearing_prep_checklists (hearing_id);

CREATE INDEX IF NOT EXISTS idx_hpc_hearing_date
  ON public.hearing_prep_checklists (user_id, hearing_date ASC);

CREATE INDEX IF NOT EXISTS idx_hpci_checklist_id
  ON public.hearing_prep_checklist_items (checklist_id);

CREATE INDEX IF NOT EXISTS idx_hpci_user_id
  ON public.hearing_prep_checklist_items (user_id);

-- ── RLS ───────────────────────────────────────────────────────────────────────
ALTER TABLE public.hearing_prep_checklists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hearing_prep_checklist_items ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'hearing_prep_checklists' AND policyname = 'hpc_user_policy'
  ) THEN
    CREATE POLICY hpc_user_policy ON public.hearing_prep_checklists
      FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'hearing_prep_checklist_items' AND policyname = 'hpci_user_policy'
  ) THEN
    CREATE POLICY hpci_user_policy ON public.hearing_prep_checklist_items
      FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- ── Updated_at trigger ────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger WHERE tgname = 'hpc_updated_at'
  ) THEN
    CREATE TRIGGER hpc_updated_at
      BEFORE UPDATE ON public.hearing_prep_checklists
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger WHERE tgname = 'hpci_updated_at'
  ) THEN
    CREATE TRIGGER hpci_updated_at
      BEFORE UPDATE ON public.hearing_prep_checklist_items
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;
END $$;
