-- ============================================================
-- SCHEDULER TOOL 3 — Prompt Block 4.3 Enhancements
-- Adds hearing_time, court, judge, outcome_recorded to hearings
-- (already exist from unified spine — idempotent adds only)
-- Adds deadline_items table for position statements, witness
-- statements, Form E, expert reports, CAFCASS Section 7.
-- Updates bundle_deadline calculation to exclude English public
-- holidays per PD27A 2026 (5 working days, non-negotiable).
-- ============================================================

-- Ensure all required columns exist on hearings table
ALTER TABLE public.hearings
  ADD COLUMN IF NOT EXISTS hearing_time TIME,
  ADD COLUMN IF NOT EXISTS court TEXT,
  ADD COLUMN IF NOT EXISTS judge TEXT,
  ADD COLUMN IF NOT EXISTS bundle_deadline DATE,
  ADD COLUMN IF NOT EXISTS checklist_id UUID,
  ADD COLUMN IF NOT EXISTS outcome_recorded BOOLEAN DEFAULT FALSE;

-- ============================================================
-- DEADLINE ITEMS TABLE
-- Tracks position statements, witness statements, Form E,
-- expert reports, CAFCASS Section 7 per directions orders.
-- ============================================================
CREATE TABLE IF NOT EXISTS public.deadline_items (
  deadline_id    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id        UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  hearing_id     UUID REFERENCES public.hearings(hearing_id) ON DELETE SET NULL,
  deadline_type  TEXT NOT NULL,
  due_date       DATE NOT NULL,
  description    TEXT,
  completed      BOOLEAN DEFAULT FALSE,
  created_at     TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_deadline_items_case_id
  ON public.deadline_items (case_id, due_date ASC);

-- ============================================================
-- ENGLISH PUBLIC HOLIDAYS TABLE
-- Stores known English bank holidays for bundle deadline calc.
-- ============================================================
CREATE TABLE IF NOT EXISTS public.english_public_holidays (
  holiday_date DATE PRIMARY KEY,
  holiday_name TEXT NOT NULL
);

-- Insert known English public holidays 2025–2027
-- Source: GOV.UK bank holidays
INSERT INTO public.english_public_holidays (holiday_date, holiday_name) VALUES
  ('2025-01-01', 'New Year''s Day'),
  ('2025-04-18', 'Good Friday'),
  ('2025-04-21', 'Easter Monday'),
  ('2025-05-05', 'Early May bank holiday'),
  ('2025-05-26', 'Spring bank holiday'),
  ('2025-08-25', 'Summer bank holiday'),
  ('2025-12-25', 'Christmas Day'),
  ('2025-12-26', 'Boxing Day'),
  ('2026-01-01', 'New Year''s Day'),
  ('2026-04-03', 'Good Friday'),
  ('2026-04-06', 'Easter Monday'),
  ('2026-05-04', 'Early May bank holiday'),
  ('2026-05-25', 'Spring bank holiday'),
  ('2026-08-31', 'Summer bank holiday'),
  ('2026-12-25', 'Christmas Day'),
  ('2026-12-28', 'Boxing Day (substitute)'),
  ('2027-01-01', 'New Year''s Day'),
  ('2027-03-26', 'Good Friday'),
  ('2027-03-29', 'Easter Monday'),
  ('2027-05-03', 'Early May bank holiday'),
  ('2027-05-31', 'Spring bank holiday'),
  ('2027-08-30', 'Summer bank holiday'),
  ('2027-12-27', 'Christmas Day (substitute)'),
  ('2027-12-28', 'Boxing Day (substitute)')
ON CONFLICT (holiday_date) DO NOTHING;

-- ============================================================
-- UPDATED BUNDLE DEADLINE FUNCTION
-- PD27A 2026: 5 working days before hearing date
-- Excludes weekends AND English public holidays
-- This is non-negotiable. Never 2 days. Never pre-2026 rules.
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_bundle_deadline(hearing_date DATE)
RETURNS DATE
LANGUAGE plpgsql
STABLE
AS $func$
DECLARE
  working_days_remaining INTEGER := 5;
  check_date DATE := hearing_date - INTERVAL '1 day';
  is_holiday BOOLEAN;
BEGIN
  WHILE working_days_remaining > 0 LOOP
    -- Skip weekends (0=Sunday, 6=Saturday)
    IF EXTRACT(DOW FROM check_date) NOT IN (0, 6) THEN
      -- Check if it's an English public holiday
      SELECT EXISTS(
        SELECT 1 FROM public.english_public_holidays
        WHERE holiday_date = check_date
      ) INTO is_holiday;

      IF NOT is_holiday THEN
        working_days_remaining := working_days_remaining - 1;
      END IF;
    END IF;

    IF working_days_remaining > 0 THEN
      check_date := check_date - INTERVAL '1 day';
    END IF;
  END LOOP;
  RETURN check_date;
END;
$func$;

-- Recreate trigger to use updated function
DROP TRIGGER IF EXISTS trg_set_bundle_deadline ON public.hearings;

CREATE OR REPLACE FUNCTION public.set_bundle_deadline()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  -- Always recalculate when hearing_date changes
  IF NEW.hearing_date IS NOT NULL THEN
    NEW.bundle_deadline := public.calculate_bundle_deadline(NEW.hearing_date);
  END IF;
  RETURN NEW;
END;
$func$;

CREATE TRIGGER trg_set_bundle_deadline
  BEFORE INSERT OR UPDATE OF hearing_date ON public.hearings
  FOR EACH ROW EXECUTE FUNCTION public.set_bundle_deadline();

-- ============================================================
-- RLS POLICIES
-- ============================================================
ALTER TABLE public.deadline_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "deadline_items_user_access" ON public.deadline_items;
CREATE POLICY "deadline_items_user_access" ON public.deadline_items
  FOR ALL USING (
    case_id IN (
      SELECT id FROM public.cases WHERE user_id = auth.uid()
    )
  );

ALTER TABLE public.english_public_holidays ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "english_public_holidays_read" ON public.english_public_holidays;
CREATE POLICY "english_public_holidays_read" ON public.english_public_holidays
  FOR SELECT USING (true);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_hearings_case_date
  ON public.hearings (case_id, hearing_date ASC);

CREATE INDEX IF NOT EXISTS idx_alerts_case_due
  ON public.alerts (case_id, due_date ASC);
