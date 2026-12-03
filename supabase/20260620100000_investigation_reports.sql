-- ============================================================================
-- Document Investigator — persisted investigation reports
-- ----------------------------------------------------------------------------
-- Stores the FULL investigation report text for every analysed document so the
-- user can re-open a past report from History without re-running the analysis.
-- A document may be analysed without being linked to a case, so case_id is
-- nullable. All API access uses the service role (RLS is bypassed there); the
-- owner RLS policy below covers any direct client reads.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.investigation_reports (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id          UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    case_id          UUID REFERENCES public.cases(id) ON DELETE SET NULL,
    source_file_id   UUID,                         -- file_uploads.id of the analysed document
    doc_name         TEXT NOT NULL,                -- report title
    source_doc_name  TEXT,                         -- original document name
    report_content   TEXT NOT NULL,                -- full markdown report
    pushed_to        TEXT[] DEFAULT '{}',
    investigated_at  TIMESTAMPTZ DEFAULT now(),
    created_at       TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_investigation_reports_user
    ON public.investigation_reports(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_investigation_reports_source
    ON public.investigation_reports(source_file_id);
CREATE INDEX IF NOT EXISTS idx_investigation_reports_case
    ON public.investigation_reports(case_id);

ALTER TABLE public.investigation_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS investigation_reports_owner ON public.investigation_reports;
CREATE POLICY investigation_reports_owner ON public.investigation_reports
    FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

GRANT ALL ON public.investigation_reports TO authenticated;
GRANT ALL ON public.investigation_reports TO service_role;
