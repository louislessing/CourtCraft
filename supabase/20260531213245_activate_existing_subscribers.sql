-- Activate subscription_status for existing paid subscribers
-- These users have already paid and should have completely unrestricted access

DO $$
DECLARE
  updated_count INTEGER;
BEGIN
  UPDATE public.user_profiles
  SET subscription_status = 'active',
      updated_at = now()
  WHERE id IN (
    SELECT id FROM auth.users
    WHERE email IN (
      'demo@courtcraft.io',
      'demo1@courtcraft.io',
      'natasa.maric.37@hotmail.com',
      'jaytalamo@hotmail.co.uk',
      'jaynedarling@proton.me',
      'limpopopro@yahoo.com',
      'telf1980@yahoo.co.uk',
      'louis.lessing@gmail.com'
    )
  );

  GET DIAGNOSTICS updated_count = ROW_COUNT;
  RAISE NOTICE 'Updated subscription_status to active for % user(s)', updated_count;
END $$;
