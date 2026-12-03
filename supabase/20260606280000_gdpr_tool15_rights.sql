-- GDPR Tool 15 — All 8 UK GDPR Rights + Article 9 Protocol
-- Migration: 20260606280000_gdpr_tool15_rights.sql

-- ── Extend gdpr_request_type enum with new right types ────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    WHERE enumlabel = 'automated_decision'
    AND enumtypid = (SELECT oid FROM pg_type WHERE typname = 'gdpr_request_type')
  ) THEN
    ALTER TYPE public.gdpr_request_type ADD VALUE 'automated_decision';
  END IF;
END;
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    WHERE enumlabel = 'withdraw_consent'
    AND enumtypid = (SELECT oid FROM pg_type WHERE typname = 'gdpr_request_type')
  ) THEN
    ALTER TYPE public.gdpr_request_type ADD VALUE 'withdraw_consent';
  END IF;
END;
$$;

-- ── Extend gdpr_requests table ────────────────────────────────────────────────
ALTER TABLE public.gdpr_requests
  ADD COLUMN IF NOT EXISTS right_article         TEXT,
  ADD COLUMN IF NOT EXISTS deadline              TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS case_id               UUID,
  ADD COLUMN IF NOT EXISTS processing_restricted BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS article9_logged       BOOLEAN DEFAULT FALSE;

-- ── Extend audit_log table for Article 9 protocol ────────────────────────────
ALTER TABLE public.audit_log
  ADD COLUMN IF NOT EXISTS article9_processing   BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS article9_legal_basis  TEXT;

-- ── Extend cases table for Article 18 restriction ────────────────────────────
ALTER TABLE public.cases
  ADD COLUMN IF NOT EXISTS processing_restricted BOOLEAN DEFAULT FALSE;

-- ── Indexes ───────────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_gdpr_requests_right_article
  ON public.gdpr_requests(right_article);

CREATE INDEX IF NOT EXISTS idx_gdpr_requests_deadline
  ON public.gdpr_requests(deadline);

CREATE INDEX IF NOT EXISTS idx_gdpr_requests_article9
  ON public.gdpr_requests(article9_logged)
  WHERE article9_logged = TRUE;

CREATE INDEX IF NOT EXISTS idx_audit_log_article9
  ON public.audit_log(article9_processing)
  WHERE article9_processing = TRUE;

CREATE INDEX IF NOT EXISTS idx_audit_log_user_id
  ON public.audit_log(user_id);
