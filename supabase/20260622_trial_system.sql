-- Trial system migration
-- Adds trial fields to user_profiles, creates check_trial_status function,
-- creates duplicate_flags table

-- Add trial columns to user_profiles (with IF NOT EXISTS guards)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'user_profiles' AND column_name = 'trial_start_date') THEN
    ALTER TABLE public.user_profiles ADD COLUMN trial_start_date TIMESTAMPTZ;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'user_profiles' AND column_name = 'trial_end_date') THEN
    ALTER TABLE public.user_profiles ADD COLUMN trial_end_date TIMESTAMPTZ;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'user_profiles' AND column_name = 'trial_expired') THEN
    ALTER TABLE public.user_profiles ADD COLUMN trial_expired BOOLEAN DEFAULT FALSE;
  END IF;
  -- subscription_status may already exist; update default if adding fresh
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'user_profiles' AND column_name = 'subscription_status') THEN
    ALTER TABLE public.user_profiles ADD COLUMN subscription_status TEXT DEFAULT 'trial';
  END IF;
END $$;

-- Function: check_trial_status
CREATE OR REPLACE FUNCTION public.check_trial_status(p_user_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_status TEXT;
  v_trial_end TIMESTAMPTZ;
BEGIN
  SELECT subscription_status, trial_end_date
  INTO v_status, v_trial_end
  FROM public.user_profiles
  WHERE id = p_user_id;

  IF v_status = 'active' THEN
    RETURN 'active';
  ELSIF v_status = 'trial' AND v_trial_end IS NOT NULL AND NOW() < v_trial_end THEN
    RETURN 'trial';
  ELSIF v_status = 'trial' AND (v_trial_end IS NULL OR NOW() >= v_trial_end) THEN
    -- Auto-expire
    UPDATE public.user_profiles SET subscription_status = 'expired', trial_expired = TRUE, updated_at = NOW()
    WHERE id = p_user_id AND subscription_status = 'trial';
    RETURN 'expired';
  ELSE
    RETURN COALESCE(v_status, 'expired');
  END IF;
END;
$$;

-- RLS: users can only read their own trial status
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'users_read_own_trial_status'
  ) THEN
    CREATE POLICY users_read_own_trial_status ON public.user_profiles
      FOR SELECT USING (auth.uid() = id);
  END IF;
END $$;

-- duplicate_flags table
CREATE TABLE IF NOT EXISTS public.duplicate_flags (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  flagged_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  flag_type TEXT NOT NULL CHECK (flag_type IN ('duplicate_email', 'duplicate_name_email', 'duplicate_payment')),
  details JSONB,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  resolved BOOLEAN DEFAULT FALSE
);

-- RLS for duplicate_flags (admin only via service role)
ALTER TABLE public.duplicate_flags ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'duplicate_flags' AND policyname = 'service_role_all_duplicate_flags'
  ) THEN
    CREATE POLICY service_role_all_duplicate_flags ON public.duplicate_flags
      USING (true) WITH CHECK (true);
  END IF;
END $$;
