-- Migration: admin_settings table for vault password and first-login tracking
-- Timestamp: 20260412224530

CREATE TABLE IF NOT EXISTS public.admin_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Disable RLS — this table is only accessed via service role key server-side
ALTER TABLE public.admin_settings DISABLE ROW LEVEL SECURITY;

-- Seed: vault first-login flag (false = password change required on first vault login)
INSERT INTO public.admin_settings (key, value, updated_at)
VALUES ('vault_first_login_done', 'false', NOW())
ON CONFLICT (key) DO NOTHING;
