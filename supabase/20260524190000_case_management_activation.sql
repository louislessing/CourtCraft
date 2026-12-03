-- ============================================================
-- Case Management Activation Migration
-- Adds case_id to court_filings, creates case_parties table
-- ============================================================

-- 1. Add case_id to court_filings if missing
ALTER TABLE public.court_filings
ADD COLUMN IF NOT EXISTS case_id UUID REFERENCES public.cases(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_court_filings_case_id ON public.court_filings(case_id);

-- 2. Create case_parties table (solicitors, CAFCASS officers, experts, etc.)
CREATE TABLE IF NOT EXISTS public.case_parties (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    case_id UUID NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'Other',
    organisation TEXT,
    email TEXT,
    phone TEXT,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_case_parties_case_id ON public.case_parties(case_id);
CREATE INDEX IF NOT EXISTS idx_case_parties_user_id ON public.case_parties(user_id);

-- 3. Enable RLS on case_parties
ALTER TABLE public.case_parties ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "users_manage_own_case_parties" ON public.case_parties;
CREATE POLICY "users_manage_own_case_parties" ON public.case_parties
FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- 4. Extend comm_channel enum to include additional channels used by the app
DO $$
BEGIN
    -- Add 'Solicitor' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'Solicitor'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'Solicitor';
    END IF;

    -- Add 'CAFCASS' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'CAFCASS'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'CAFCASS';
    END IF;

    -- Add 'Court' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'Court'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'Court';
    END IF;

    -- Add 'Text Message' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'Text Message'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'Text Message';
    END IF;

    -- Add 'Phone Call' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'Phone Call'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'Phone Call';
    END IF;

    -- Add 'Other' if not present
    IF NOT EXISTS (
        SELECT 1 FROM pg_enum
        WHERE enumtypid = 'public.comm_channel'::regtype
        AND enumlabel = 'Other'
    ) THEN
        ALTER TYPE public.comm_channel ADD VALUE 'Other';
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'comm_channel enum extension: %', SQLERRM;
END $$;
