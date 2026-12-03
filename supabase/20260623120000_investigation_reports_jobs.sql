-- ============================================================================
-- Document Investigator — async job support
-- ----------------------------------------------------------------------------
-- The live site runs on Netlify, whose synchronous functions are killed long
-- before a full AI analysis (60–90s) can finish, producing a 504 "Inactivity
-- Timeout". The analysis now runs in a Netlify Background Function (up to 15
-- minutes) and the client polls investigation_reports for the result.
--
-- A row is created up-front with status='processing' (empty report_content),
-- then updated to status='complete' (with the full report) or status='error'
-- (with an error_message) once the background job finishes.
-- ============================================================================

ALTER TABLE public.investigation_reports
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'complete',
    ADD COLUMN IF NOT EXISTS error_message TEXT;

-- report_content starts empty while the job runs; relax the NOT NULL guard.
ALTER TABLE public.investigation_reports
    ALTER COLUMN report_content DROP NOT NULL;

CREATE INDEX IF NOT EXISTS idx_investigation_reports_status
    ON public.investigation_reports(user_id, status, created_at DESC);
