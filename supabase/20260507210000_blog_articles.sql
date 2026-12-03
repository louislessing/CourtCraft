-- Blog Articles table (shared with courtcraft3457 project)
-- Articles are written/published from the other project and read here

CREATE TABLE IF NOT EXISTS public.blog_articles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  excerpt TEXT,
  content TEXT,
  category TEXT,
  author TEXT,
  cover_image TEXT,
  slug TEXT,
  read_time TEXT,
  status TEXT NOT NULL DEFAULT 'published',
  published_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_blog_articles_status ON public.blog_articles(status);
CREATE INDEX IF NOT EXISTS idx_blog_articles_published_at ON public.blog_articles(published_at DESC);

ALTER TABLE public.blog_articles ENABLE ROW LEVEL SECURITY;

-- Public read access — anyone can read published articles
DROP POLICY IF EXISTS "public_can_read_blog_articles" ON public.blog_articles;
CREATE POLICY "public_can_read_blog_articles"
  ON public.blog_articles
  FOR SELECT
  TO public
  USING (status = 'published');
