-- ============================================================
-- CourtCraft Advocate — Jurisdiction-Aware System
-- Migration: 20260507100000_jurisdiction_system.sql
-- ============================================================

-- 1. Create user_jurisdiction table
CREATE TABLE IF NOT EXISTS public.user_jurisdictions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.user_profiles(id) ON DELETE CASCADE,
  country_code TEXT NOT NULL DEFAULT 'EW',
  country_name TEXT NOT NULL DEFAULT 'England & Wales',
  region_code TEXT,
  region_name TEXT,
  court_centre TEXT,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (user_id)
);

-- 2. Indexes
CREATE INDEX IF NOT EXISTS idx_user_jurisdictions_user_id ON public.user_jurisdictions(user_id);

-- 3. Enable RLS
ALTER TABLE public.user_jurisdictions ENABLE ROW LEVEL SECURITY;

-- 4. RLS Policies
DROP POLICY IF EXISTS "users_manage_own_jurisdiction" ON public.user_jurisdictions;
CREATE POLICY "users_manage_own_jurisdiction"
ON public.user_jurisdictions
FOR ALL
TO authenticated
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());

-- 5. Updated_at trigger function (reuse or create)
CREATE OR REPLACE FUNCTION public.update_user_jurisdictions_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_user_jurisdictions_updated_at ON public.user_jurisdictions;
CREATE TRIGGER set_user_jurisdictions_updated_at
  BEFORE UPDATE ON public.user_jurisdictions
  FOR EACH ROW
  EXECUTE FUNCTION public.update_user_jurisdictions_updated_at();
