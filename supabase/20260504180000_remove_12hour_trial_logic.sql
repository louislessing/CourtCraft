-- ============================================================
-- Remove 12-Hour Trial Logic — Activate 1-Question Free Offer
-- Replaces time-based trial with the 1-question free offer model.
-- ============================================================

-- 1. Nullify trial_expires_at for users who were given a 12-hour trial
--    but never converted to a paid subscription.
--    These users now operate under the 1-question free offer model.
UPDATE public.user_profiles
SET
  trial_expires_at = NULL,
  trial_started_at = NULL,
  subscription_status = CASE
    WHEN subscription_status = 'trialing' THEN 'inactive'
    ELSE subscription_status
  END,
  updated_at = NOW()
WHERE
  subscription_status = 'trialing'
  AND (trial_expires_at IS NULL OR trial_expires_at < NOW());

-- 2. Replace is_in_free_trial — now based on 1-question offer flag,
--    not a time window. Returns false (time-based trial no longer exists).
CREATE OR REPLACE FUNCTION public.is_in_free_trial(p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  -- The 12-hour time-based trial has been replaced by the 1-question offer.
  -- Trial access is now determined by subscription_status = 'active' only.
  -- This function is retained for backward compatibility and always returns false.
  SELECT false;
$$;

-- 3. Replace has_full_access — full access requires an active subscription.
--    The 1-question offer is handled at the application layer (AIAgentDrawer).
CREATE OR REPLACE FUNCTION public.has_full_access(p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id = p_user_id
      AND up.subscription_status = 'active'
  );
$$;

-- 4. Drop the trial expiry index (no longer needed for time-based queries)
DROP INDEX IF EXISTS public.idx_user_profiles_trial_expires_at;

-- 5. Also clean up any subscriptions still in 'trialing' status
--    that have no active Stripe subscription (orphaned trial rows).
UPDATE public.subscriptions
SET
  status = 'inactive',
  updated_at = NOW()
WHERE
  status = 'trialing'
  AND (current_period_end IS NULL OR current_period_end < NOW());
