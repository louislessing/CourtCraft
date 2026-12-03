-- Document Uploader AI Summary Migration
-- Adds AI processing columns to file_uploads and creates processed_documents table

-- Add AI summary columns to existing file_uploads table
ALTER TABLE public.file_uploads
ADD COLUMN IF NOT EXISTS ai_summary TEXT,
ADD COLUMN IF NOT EXISTS ai_document_type TEXT,
ADD COLUMN IF NOT EXISTS ai_key_facts JSONB DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS ai_parties JSONB DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS ai_dates JSONB DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS ai_legal_significance TEXT,
ADD COLUMN IF NOT EXISTS ai_processed_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS extracted_text TEXT,
ADD COLUMN IF NOT EXISTS category TEXT,
ADD COLUMN IF NOT EXISTS description TEXT;

-- Index for fast lookup of AI-processed documents
CREATE INDEX IF NOT EXISTS idx_file_uploads_ai_processed ON public.file_uploads(user_id, ai_processed_at) WHERE ai_processed_at IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_file_uploads_context_uploader ON public.file_uploads(user_id, context) WHERE context = 'document-uploader';
