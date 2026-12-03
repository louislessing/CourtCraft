-- ============================================================
-- PROMPT BLOCK 5.3 — TOOL 9: DOCUMENT INVESTIGATOR
-- Migration: investigation_report doc_type support
-- Adds index for investigation_report queries and ensures
-- documents table supports the investigation_report doc_type.
-- ============================================================

-- Ensure documents table has the source_doc_id column for linking
-- investigation reports back to their source document
ALTER TABLE public.documents
  ADD COLUMN IF NOT EXISTS source_doc_id UUID REFERENCES public.documents(id) ON DELETE SET NULL;

-- Index for investigation_report queries (Governing Rule 4)
CREATE INDEX IF NOT EXISTS idx_documents_investigation_report
  ON public.documents (user_id, doc_type, created_at DESC)
  WHERE doc_type = 'investigation_report';

-- Index for source_doc_id lookups (cross-reference mapping)
CREATE INDEX IF NOT EXISTS idx_documents_source_doc_id
  ON public.documents (source_doc_id)
  WHERE source_doc_id IS NOT NULL;

-- Ensure audit_log has the tool column indexed for document_investigator queries
CREATE INDEX IF NOT EXISTS idx_audit_log_tool_document_investigator
  ON public.audit_log (tool, case_id, timestamp DESC)
  WHERE tool = 'document_investigator';
