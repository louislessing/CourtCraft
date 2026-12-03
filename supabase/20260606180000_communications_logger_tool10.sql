-- ============================================================
-- COMMUNICATIONS LOGGER — Tool 10 (Prompt Block 5.4)
-- Extends communications table with all mandatory log fields
-- and adds indexes for court-ready export queries.
-- ============================================================

-- Extend communications table with Tool 10 mandatory fields
-- (comm_time, comm_type, parties, summary, verbatim_extract,
--  flagged, response_required, response_deadline, response_date
--  were added in unified_data_spine — add only what's missing)

ALTER TABLE public.communications
  ADD COLUMN IF NOT EXISTS flag_reasons TEXT[] DEFAULT '{}'::TEXT[],
  ADD COLUMN IF NOT EXISTS content_type TEXT DEFAULT 'verbatim' CHECK (content_type IN ('verbatim', 'user_summary')),
  ADD COLUMN IF NOT EXISTS comm_time TIME,
  ADD COLUMN IF NOT EXISTS comm_type TEXT,
  ADD COLUMN IF NOT EXISTS parties TEXT,
  ADD COLUMN IF NOT EXISTS summary TEXT,
  ADD COLUMN IF NOT EXISTS verbatim_extract TEXT,
  ADD COLUMN IF NOT EXISTS flagged BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS response_required BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS response_deadline DATE,
  ADD COLUMN IF NOT EXISTS response_date DATE,
  ADD COLUMN IF NOT EXISTS responded BOOLEAN DEFAULT FALSE;

-- Sync flagged → is_flagged on insert/update via trigger
CREATE OR REPLACE FUNCTION public.sync_comm_flagged()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  -- Keep flagged and is_flagged in sync
  IF NEW.flagged IS DISTINCT FROM OLD.flagged THEN
    NEW.is_flagged := NEW.flagged;
  END IF;
  IF NEW.is_flagged IS DISTINCT FROM OLD.is_flagged THEN
    NEW.flagged := NEW.is_flagged;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_comm_flagged ON public.communications;
CREATE TRIGGER trg_sync_comm_flagged
  BEFORE UPDATE ON public.communications
  FOR EACH ROW EXECUTE FUNCTION public.sync_comm_flagged();

-- Indexes for court-ready export and dashboard queries
CREATE INDEX IF NOT EXISTS idx_comms_case_flagged
  ON public.communications(case_id, is_flagged);

CREATE INDEX IF NOT EXISTS idx_comms_case_date
  ON public.communications(case_id, comm_date DESC);

CREATE INDEX IF NOT EXISTS idx_comms_comm_type
  ON public.communications(comm_type);

CREATE INDEX IF NOT EXISTS idx_comms_response_required
  ON public.communications(response_required, responded, response_deadline);

-- Audit log index for communications_logger tool queries
CREATE INDEX IF NOT EXISTS idx_audit_log_comms_tool
  ON public.audit_log(tool, case_id)
  WHERE tool = 'communications_logger';

-- ============================================================
-- NOTE: No DELETE is permitted on communications per Tool 10
-- Governing Rule 4. Only GDPR erasure process may remove data
-- with audit trail preserved.
-- ============================================================
