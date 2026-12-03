-- Hearing Preparation Checklist: ensure event_type column exists on court_dates
-- The checklist drawer reads event_type to auto-populate the correct checklist.
-- This migration is idempotent and safe to run multiple times.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'court_dates'
      AND column_name = 'event_type'
  ) THEN
    ALTER TABLE public.court_dates ADD COLUMN event_type text;
  END IF;
END $$;

-- Add an index on event_date + user_id for efficient upcoming hearing queries
CREATE INDEX IF NOT EXISTS idx_court_dates_user_event_date
  ON public.court_dates (user_id, event_date ASC);
