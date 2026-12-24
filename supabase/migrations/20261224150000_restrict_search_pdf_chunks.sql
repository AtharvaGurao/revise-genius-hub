-- search_pdf_chunks ran as SECURITY DEFINER with no user filter, so anyone
-- holding the public anon key could call it through the API (for example with
-- a match_threshold of -1) and read every user's PDF text. Recreate it so it
-- runs with the caller's permissions (row level security applies), always
-- filters by owner, and can't be called by signed-out visitors.
DROP FUNCTION IF EXISTS public.search_pdf_chunks(vector(1536), float, int, uuid);

CREATE OR REPLACE FUNCTION public.search_pdf_chunks(
  query_embedding vector(1536),
  match_threshold float,
  match_count int,
  filter_user_id uuid,
  filter_pdf_id uuid DEFAULT NULL
)
RETURNS TABLE (
  id uuid,
  pdf_id uuid,
  chunk_text text,
  page_number integer,
  similarity float
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    pdf_chunks.id,
    pdf_chunks.pdf_id,
    pdf_chunks.chunk_text,
    pdf_chunks.page_number,
    1 - (pdf_chunks.embedding <=> query_embedding) as similarity
  FROM public.pdf_chunks
  WHERE
    pdf_chunks.user_id = filter_user_id
    AND (filter_pdf_id IS NULL OR pdf_chunks.pdf_id = filter_pdf_id)
    AND 1 - (pdf_chunks.embedding <=> query_embedding) > match_threshold
  ORDER BY pdf_chunks.embedding <=> query_embedding
  LIMIT match_count;
END;
$$;

REVOKE ALL ON FUNCTION public.search_pdf_chunks(vector(1536), float, int, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_pdf_chunks(vector(1536), float, int, uuid, uuid) TO authenticated, service_role;
