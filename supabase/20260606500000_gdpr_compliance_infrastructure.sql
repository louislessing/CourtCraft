-- ============================================================
-- PROMPT BLOCK 10.1 — GDPR & PRIVACY ARCHITECTURE
-- Article 28 Processor Register & Special Category Data Tracking
-- ============================================================

-- Article 28 processor register table
CREATE TABLE IF NOT EXISTS public.processor_register (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  processor_id TEXT NOT NULL UNIQUE,
  processor_name TEXT NOT NULL,
  role TEXT NOT NULL,
  processing_activity TEXT NOT NULL,
  data_categories JSONB NOT NULL DEFAULT '[]',
  special_category BOOLEAN NOT NULL DEFAULT FALSE,
  location TEXT NOT NULL,
  transfer_mechanism TEXT NOT NULL,
  dpa_status TEXT NOT NULL DEFAULT 'pending' CHECK (dpa_status IN ('executed', 'pending', 'covered_by_service_agreement')),
  dpa_url TEXT,
  processing_instructions TEXT NOT NULL,
  sub_processors JSONB NOT NULL DEFAULT '[]',
  retention_by_processor TEXT,
  last_reviewed DATE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Enable RLS on processor_register (admin-only access)
ALTER TABLE public.processor_register ENABLE ROW LEVEL SECURITY;

-- Only service role can read/write processor register
CREATE POLICY "Service role full access to processor_register"
  ON public.processor_register
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- GDPR special category data audit log enhancements
-- Add special_category_flag to audit_log if not present
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'audit_log'
      AND column_name = 'special_category_flag'
  ) THEN
    ALTER TABLE public.audit_log ADD COLUMN special_category_flag BOOLEAN DEFAULT FALSE;
  END IF;
END $$;

-- Add lawful_basis to audit_log if not present
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'audit_log'
      AND column_name = 'lawful_basis'
  ) THEN
    ALTER TABLE public.audit_log ADD COLUMN lawful_basis TEXT;
  END IF;
END $$;

-- GDPR compliance infrastructure tracking table
-- Tracks status of all 6 compliance infrastructure pages as live documents
CREATE TABLE IF NOT EXISTS public.gdpr_compliance_infrastructure (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  page_path TEXT NOT NULL UNIQUE,
  page_title TEXT NOT NULL,
  legal_reference TEXT NOT NULL,
  last_updated TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  next_review TIMESTAMPTZ,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'under_review', 'requires_update')),
  version TEXT NOT NULL DEFAULT '1.0',
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.gdpr_compliance_infrastructure ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Service role full access to gdpr_compliance_infrastructure"
  ON public.gdpr_compliance_infrastructure
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- Seed the 6 compliance infrastructure pages
INSERT INTO public.gdpr_compliance_infrastructure
  (page_path, page_title, legal_reference, next_review, version, notes)
VALUES
  ('/dpia', 'Data Protection Impact Assessment', 'Article 35 UK GDPR', NOW() + INTERVAL '1 year', '1.0',
   'DUAA 2025 Article 22B automated processing documentation included. Living document — update on any change to automated processing activities.'),
  ('/ropa', 'Records of Processing Activities', 'Article 30 UK GDPR', NOW() + INTERVAL '1 year', '1.0',
   'Retention schedule displayed. 10 processing activities documented.'),
  ('/lia', 'Legitimate Interests Assessment', 'Article 6(1)(f) UK GDPR', NOW() + INTERVAL '1 year', '1.0',
   'Three-part test documented for all Article 6(1)(f) processing activities.'),
  ('/compliance-register', 'Live Compliance Register', 'UK GDPR Accountability Principle Art. 5(2)', NOW() + INTERVAL '6 months', '1.0',
   'Lawful basis declarations panel added. 8 external action items tracked.'),
  ('/breach-notification', 'Article 33 Breach Notification Workflow', 'Article 33-34 UK GDPR', NOW() + INTERVAL '1 year', '1.0',
   '72-hour ICO notification procedure. Internal incident log. Article 34 individual notification trigger.'),
  ('/processor-register', 'Article 28 Data Processor Register', 'Article 28 UK GDPR', NOW() + INTERVAL '1 year', '1.0',
   '9 processors documented. DPA status tracked. Sub-processors listed. Processing instructions documented.')
ON CONFLICT (page_path) DO UPDATE SET
  last_updated = NOW(),
  notes = EXCLUDED.notes;

-- DUAA 2025 Article 22B — automated processing activities register
CREATE TABLE IF NOT EXISTS public.automated_processing_register (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  activity_name TEXT NOT NULL,
  description TEXT NOT NULL,
  involves_article9_data BOOLEAN NOT NULL DEFAULT FALSE,
  lawful_basis TEXT NOT NULL,
  technical_safeguards JSONB NOT NULL DEFAULT '[]',
  organisational_safeguards JSONB NOT NULL DEFAULT '[]',
  dpia_reference TEXT,
  last_updated TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.automated_processing_register ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Service role full access to automated_processing_register"
  ON public.automated_processing_register
  FOR ALL
  TO service_role
  USING (true)
  WITH CHECK (true);

-- Seed DUAA 2025 Article 22B automated processing activities
INSERT INTO public.automated_processing_register
  (activity_name, description, involves_article9_data, lawful_basis, technical_safeguards, organisational_safeguards, dpia_reference)
VALUES
  (
    'DASH Domestic Abuse Risk Gate',
    'Deterministic pattern matching screen applied to all user inputs before any AI processing. Routes high-risk disclosures to crisis resources. Maintains anonymised audit log.',
    TRUE,
    'Article 9(2)(g) — substantial public interest (Domestic Abuse Act 2021, Schedule 1, para 18)',
    '["Deterministic pattern matching only — no AI inference", "No personal identifiers stored in DASH log", "Non-dismissible crisis modal for CRITICAL tier", "Anonymised audit log only"]',
    '["DASH gate operates before any AI processing", "Crisis resources displayed immediately", "Audit log reviewed quarterly"]',
    '/dpia Section 2'
  ),
  (
    'AI-Assisted Legal Guidance (Live Chat)',
    'AI language model (Anthropic Claude) processes user queries to generate UK family law procedural guidance. May process special category data disclosed in chat.',
    TRUE,
    'Article 9(2)(f) — processing necessary for establishment, exercise, or defence of legal claims',
    '["DASH gate pre-screening", "Article 9 special category detection and logging", "No AI model training on user data", "Session-scoped processing only"]',
    '["Mandatory session disclaimer", "Legal advice boundary enforcement", "Safety escalation protocol", "Enhanced audit logging for Article 9 disclosures"]',
    '/dpia Section 2'
  ),
  (
    'AI Document Generation (Document Builder)',
    'AI language model generates court documents based on user-provided case data. Documents may contain special category data.',
    TRUE,
    'Article 9(2)(f) — processing necessary for establishment, exercise, or defence of legal claims',
    '["special_category=TRUE flag on vault records", "Enhanced audit logging", "Data minimisation in document generation", "No cross-case data aggregation"]',
    '["Mandatory AI disclaimer on all documents", "Human review required before court submission", "Document version control"]',
    '/dpia Section 2'
  ),
  (
    'pgvector Semantic Search on Case Data',
    'Vector embedding search across user case data for AI-assisted retrieval. May process special category data in embeddings.',
    TRUE,
    'Article 9(2)(f) — processing necessary for establishment, exercise, or defence of legal claims',
    '["SECURITY INVOKER RLS enforcement on pgvector tables", "User-scoped search only — no cross-user retrieval", "Embeddings encrypted at rest"]',
    '["Embeddings scoped to authenticated user only", "No cross-case embedding aggregation", "Embedding model documented in DPIA"]',
    '/dpia Section 2'
  )
ON CONFLICT DO NOTHING;

-- Index for performance
CREATE INDEX IF NOT EXISTS idx_audit_log_special_category
  ON public.audit_log (special_category_flag)
  WHERE special_category_flag = TRUE;

CREATE INDEX IF NOT EXISTS idx_processor_register_special_category
  ON public.processor_register (special_category)
  WHERE special_category = TRUE;
