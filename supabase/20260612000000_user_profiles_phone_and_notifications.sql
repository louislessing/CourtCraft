-- ─────────────────────────────────────────────────────────────────────────────
-- Add the `phone` and `notification_preferences` columns to user_profiles.
--
-- The Profile → Account form writes a phone number and the Notifications tab
-- writes a preferences object, but neither column existed on user_profiles.
-- The upsert therefore failed silently (its error was never inspected) and the
-- phone number "did not save". This adds the missing columns so the values
-- persist server-side. The client also mirrors phone into auth user_metadata
-- so the field works even before this migration is applied.
-- ─────────────────────────────────────────────────────────────────────────────

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS phone TEXT;

ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS notification_preferences JSONB DEFAULT '{}'::jsonb;
