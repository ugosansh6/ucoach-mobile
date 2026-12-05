-- Public catalogue associations, no private or user-specific rows. Keep RLS enabled.
CREATE POLICY exercise_muscles_authenticated_catalogue_read ON public.exercise_muscles FOR SELECT TO authenticated USING (true);
