-- ============================================================
-- Stripe Payments Rebuild Migration
-- Timestamp: 20260404190000
-- Tables already exist: subscriptions, stripe_customers, customers,
--   payments, stripe_webhook_events, user_profiles
-- This migration ensures RLS policies are correct and adds
-- any missing columns/indexes.
-- ============================================================

-- ── 1. Ensure stripe_customer_id column on user_profiles ──────────────────
ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS stripe_customer_id TEXT;

-- ── 2. Ensure subscription_status column on user_profiles ─────────────────
ALTER TABLE public.user_profiles
  ADD COLUMN IF NOT EXISTS subscription_status TEXT DEFAULT 'inactive';

-- ── 3. Indexes ─────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_subscriptions_user_id
  ON public.subscriptions(user_id);

CREATE INDEX IF NOT EXISTS idx_subscriptions_stripe_subscription_id
  ON public.subscriptions(stripe_subscription_id);

CREATE INDEX IF NOT EXISTS idx_subscriptions_status
  ON public.subscriptions(status);

CREATE INDEX IF NOT EXISTS idx_stripe_customers_user_id
  ON public.stripe_customers(user_id);

CREATE INDEX IF NOT EXISTS idx_stripe_customers_stripe_customer_id
  ON public.stripe_customers(stripe_customer_id);

CREATE INDEX IF NOT EXISTS idx_payments_user_id
  ON public.payments(user_id);

CREATE INDEX IF NOT EXISTS idx_stripe_webhook_events_event_type
  ON public.stripe_webhook_events(event_type);

-- ── 4. Enable RLS on all Stripe tables ────────────────────────────────────
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stripe_customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stripe_webhook_events ENABLE ROW LEVEL SECURITY;

-- ── 5. RLS Policies: subscriptions ────────────────────────────────────────
DROP POLICY IF EXISTS "users_view_own_subscriptions" ON public.subscriptions;
CREATE POLICY "users_view_own_subscriptions"
  ON public.subscriptions
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "service_manage_subscriptions" ON public.subscriptions;
CREATE POLICY "service_manage_subscriptions"
  ON public.subscriptions
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- ── 6. RLS Policies: stripe_customers ─────────────────────────────────────
DROP POLICY IF EXISTS "users_view_own_stripe_customers" ON public.stripe_customers;
CREATE POLICY "users_view_own_stripe_customers"
  ON public.stripe_customers
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "service_manage_stripe_customers" ON public.stripe_customers;
CREATE POLICY "service_manage_stripe_customers"
  ON public.stripe_customers
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- ── 7. RLS Policies: customers ────────────────────────────────────────────
DROP POLICY IF EXISTS "users_view_own_customers" ON public.customers;
CREATE POLICY "users_view_own_customers"
  ON public.customers
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "service_manage_customers" ON public.customers;
CREATE POLICY "service_manage_customers"
  ON public.customers
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- ── 8. RLS Policies: payments ─────────────────────────────────────────────
DROP POLICY IF EXISTS "users_view_own_payments" ON public.payments;
CREATE POLICY "users_view_own_payments"
  ON public.payments
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "service_manage_payments" ON public.payments;
CREATE POLICY "service_manage_payments"
  ON public.payments
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- ── 9. RLS Policies: stripe_webhook_events (service_role only) ────────────
DROP POLICY IF EXISTS "service_manage_webhook_events" ON public.stripe_webhook_events;
CREATE POLICY "service_manage_webhook_events"
  ON public.stripe_webhook_events
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- ── 10. Function: sync subscription status to user_profiles ───────────────
CREATE OR REPLACE FUNCTION public.sync_subscription_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE public.user_profiles
  SET
    subscription_status = NEW.status,
    stripe_customer_id  = COALESCE(NEW.stripe_customer_id, stripe_customer_id),
    updated_at          = CURRENT_TIMESTAMP
  WHERE id = NEW.user_id;
  RETURN NEW;
END;
$$;

-- ── 11. Trigger: auto-sync subscription status ────────────────────────────
DROP TRIGGER IF EXISTS on_subscription_change ON public.subscriptions;
CREATE TRIGGER on_subscription_change
  AFTER INSERT OR UPDATE ON public.subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_subscription_status();
