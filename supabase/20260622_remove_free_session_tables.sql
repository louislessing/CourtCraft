-- Remove free session tables and columns
-- All drops use IF EXISTS guards

-- Drop the free sessions claimed table
DROP TABLE IF EXISTS public.mckenzie_free_sessions_claimed CASCADE;

-- Remove free session columns from mckenzie_sessions if they exist
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'mckenzie_sessions' AND column_name = 'is_free_session') THEN
    ALTER TABLE public.mckenzie_sessions DROP COLUMN is_free_session;
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'mckenzie_sessions' AND column_name = 'guest_email') THEN
    ALTER TABLE public.mckenzie_sessions DROP COLUMN guest_email;
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'mckenzie_sessions' AND column_name = 'guest_name') THEN
    ALTER TABLE public.mckenzie_sessions DROP COLUMN guest_name;
  END IF;
END $$;
