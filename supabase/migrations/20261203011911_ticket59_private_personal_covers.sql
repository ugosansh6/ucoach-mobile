INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('personal-covers', 'personal-covers', false, 450000, ARRAY['image/jpeg']);

CREATE TABLE public.personal_cover_assets (
 object_path text PRIMARY KEY,
 user_id uuid NOT NULL,
 status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','attached','retired','deleting')),
 changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK (object_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$' AND split_part(object_path,'/',1)=user_id::text)
);
CREATE INDEX personal_cover_assets_cleanup ON public.personal_cover_assets(status, changed_at);
ALTER TABLE public.personal_cover_assets ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.personal_cover_assets FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.personal_cover_assets TO service_role;

CREATE TABLE public.personal_cover_records (
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 content_kind text NOT NULL CHECK (content_kind IN ('routine','model','program_group','program_draft')),
 content_key text NOT NULL CHECK (length(content_key) BETWEEN 1 AND 100),
 revision uuid NOT NULL DEFAULT gen_random_uuid(),
 mode text NOT NULL CHECK (mode IN ('default','preset','photo')),
 preset text CHECK (preset IN ('strength','bodyweight','outdoor','conditioning','mobility','routine-mobility','routine-core','routine-physio','routine-conditioning')),
 object_path text UNIQUE REFERENCES public.personal_cover_assets(object_path),
 program_draft jsonb,
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY (user_id,content_kind,content_key),
 CHECK ((mode='photo')=(object_path IS NOT NULL) AND (mode='preset')=(preset IS NOT NULL)),
 CHECK (object_path IS NULL OR split_part(object_path,'/',1)=user_id::text),
 CHECK ((content_kind='program_draft')=(program_draft IS NOT NULL)),
 CHECK (program_draft IS NULL OR (jsonb_typeof(program_draft)='object' AND octet_length(program_draft::text)<=65536))
);
ALTER TABLE public.personal_cover_records ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.personal_cover_records FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.personal_cover_records TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.personal_cover_records TO service_role;
CREATE POLICY personal_cover_owner_read ON public.personal_cover_records FOR SELECT TO authenticated
 USING ((SELECT auth.uid())=user_id);

CREATE POLICY personal_cover_object_owner_read ON storage.objects FOR SELECT TO authenticated
 USING (bucket_id='personal-covers' AND split_part(name,'/',1)=(SELECT auth.uid())::text
   AND EXISTS (SELECT 1 FROM public.personal_cover_records c
     WHERE c.user_id=(SELECT auth.uid()) AND c.mode='photo' AND c.object_path=storage.objects.name));

CREATE FUNCTION public.personal_cover_commit_v1(
 p_owner uuid, p_kind text, p_key text, p_expected uuid, p_mode text, p_preset text,
 p_path text, p_draft jsonb DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
 previous public.personal_cover_records%rowtype;
 saved public.personal_cover_records%rowtype;
 asset public.personal_cover_assets%rowtype;
BEGIN
 IF p_owner IS NULL OR p_key IS NULL OR length(p_key) NOT BETWEEN 1 AND 100 THEN
   RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='22023';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(p_owner::text || '/' || p_kind || '/' || p_key, 0));

 IF p_kind='routine' THEN
   PERFORM 1 FROM public.user_routines WHERE id=p_key::uuid AND user_id=p_owner AND archived_at IS NULL FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='42501'; END IF;
 ELSIF p_kind='model' THEN
   PERFORM 1 FROM public.personal_workout_models WHERE id=p_key::uuid AND user_id=p_owner FOR KEY SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='42501'; END IF;
 ELSIF p_kind='program_group' THEN
   IF p_key NOT IN ('calisthenie','street') OR NOT EXISTS (
     SELECT 1 FROM public.personal_workout_models
     WHERE user_id=p_owner AND origin='PROGRAM' AND source_key ~ ('^'||p_key||'-[0-9]+-[0-9]+$')
   ) THEN RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='42501'; END IF;
 ELSIF p_kind<>'program_draft' THEN
   RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='22023';
 END IF;
 SELECT * INTO previous FROM public.personal_cover_records
   WHERE user_id=p_owner AND content_kind=p_kind AND content_key=p_key FOR UPDATE;
 IF previous.revision IS DISTINCT FROM p_expected THEN
   RAISE EXCEPTION 'COVER_CONFLICT' USING ERRCODE='40001';
 END IF;

 IF p_kind='program_draft' THEN
   p_draft := coalesce(p_draft, previous.program_draft);
   IF p_draft IS NULL OR p_draft->>'id' IS DISTINCT FROM p_key
     OR p_draft->>'version' IS DISTINCT FROM 'PERSONAL_PROGRAM_DRAFT_V1'
     OR p_draft->>'access' IS DISTINCT FROM 'PRIVATE'
     OR p_draft->>'author_type' IS DISTINCT FROM 'USER'
     OR p_draft->>'status' IS DISTINCT FROM 'DRAFT'
     OR jsonb_typeof(p_draft->'phases') IS DISTINCT FROM 'array'
     OR nullif(btrim(p_draft->>'title'),'') IS NULL OR p_draft ? 'cover'
   THEN RAISE EXCEPTION 'COVER_TARGET' USING ERRCODE='22023'; END IF;
 END IF;

 IF p_path IS NOT NULL AND p_path IS DISTINCT FROM previous.object_path THEN
   SELECT * INTO asset FROM public.personal_cover_assets WHERE object_path=p_path FOR UPDATE;
   IF NOT FOUND OR asset.user_id<>p_owner OR asset.status<>'pending'
     OR NOT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id='personal-covers' AND name=p_path)
   THEN RAISE EXCEPTION 'COVER_ASSET' USING ERRCODE='22023'; END IF;
   UPDATE public.personal_cover_assets SET status='attached',changed_at=clock_timestamp() WHERE object_path=p_path;
 END IF;

 INSERT INTO public.personal_cover_records(user_id,content_kind,content_key,mode,preset,object_path,program_draft)
 VALUES (p_owner,p_kind,p_key,p_mode,p_preset,p_path,p_draft)
 ON CONFLICT (user_id,content_kind,content_key) DO UPDATE SET
   revision=gen_random_uuid(), mode=excluded.mode,preset=excluded.preset,object_path=excluded.object_path,
   program_draft=excluded.program_draft,updated_at=clock_timestamp()
 RETURNING * INTO saved;
 IF previous.object_path IS NOT NULL AND previous.object_path IS DISTINCT FROM p_path THEN
   UPDATE public.personal_cover_assets SET status='retired',changed_at=clock_timestamp() WHERE object_path=previous.object_path;
 END IF;
 RETURN to_jsonb(saved)-'user_id';
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_commit_v1(uuid,text,text,uuid,text,text,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_cover_commit_v1(uuid,text,text,uuid,text,text,text,jsonb) TO service_role;

CREATE FUNCTION public.personal_cover_retire_deleted_model_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 DELETE FROM public.personal_cover_records WHERE user_id=OLD.user_id AND content_kind='model'
   AND content_key=OLD.id::text;
 RETURN OLD;
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_retire_deleted_model_v1() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER personal_cover_retire_deleted_model AFTER DELETE ON public.personal_workout_models
 FOR EACH ROW EXECUTE FUNCTION public.personal_cover_retire_deleted_model_v1();

-- Assets outlive account rows until the Storage API removes the underlying files.
CREATE FUNCTION public.personal_cover_retire_deleted_record_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF OLD.object_path IS NOT NULL THEN
   UPDATE public.personal_cover_assets SET status='retired',changed_at=clock_timestamp() WHERE object_path=OLD.object_path;
 END IF;
 RETURN OLD;
END $$;
REVOKE ALL ON FUNCTION public.personal_cover_retire_deleted_record_v1() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER personal_cover_retire_deleted_record AFTER DELETE ON public.personal_cover_records
 FOR EACH ROW EXECUTE FUNCTION public.personal_cover_retire_deleted_record_v1();
