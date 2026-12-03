-- ============================================================
-- SUPERSEDED: 12-Hour Free Trial Migration
-- This migration has been replaced by the 1-question free offer.
-- The trial_expires_at and trial_started_at columns are retained
-- for backward compatibility but the 12-hour logic is no longer active.
-- See: 20260504180000_remove_12hour_trial_logic.sql
-- ============================================================

-- Columns are kept (ADD COLUMN IF NOT EXISTS is idempotent and safe):
ALTER TABLE public.user_profiles
ADD COLUMN IF NOT EXISTS trial_expires_at TIMESTAMPTZ DEFAULT NULL;

ALTER TABLE public.user_profiles
ADD COLUMN IF NOT EXISTS trial_started_at TIMESTAMPTZ DEFAULT NULL;

-- NOTE: The 12-hour backfill UPDATE and time-based trial functions
-- have been removed. See the replacement migration for updated logic.
