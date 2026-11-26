-- Supabase Storage for Tunets photos (LR6).
-- Run in the Supabase dashboard → SQL Editor. Safe to run again (e.g.
-- after a new photo folder is added): the policies are recreated.
--
-- The app signs in with Firebase Authentication, not Supabase Auth, so it
-- calls Storage with the project's public anon key. These policies are the
-- only thing that limits what that key can do; for a learning project
-- they allow uploading and deleting, but only:
--   * in the `photos` bucket,
--   * at paths the app itself creates:
--     users/<uid>/(catches|profile|trips)/<n>.jpg,
--   * JPEG / PNG files up to 5 MB (bucket settings below).
-- Anyone who extracts the anon key from the app could still upload such
-- files, so a production app would verify the Firebase ID token instead
-- (Supabase third-party auth) and compare the path's <uid> with it.

-- 1. Bucket: public (files are read through their public URL), 5 MB,
--    images only. Same as Storage → New bucket in the dashboard.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg', 'image/png'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- 2. Policies on storage.objects (RLS is enabled on it by Supabase).
--    Reading files needs no policy: the bucket is public.

-- Upload a new photo (the app never overwrites: every photo gets a new
-- name, so there is no UPDATE policy).
drop policy if exists "tunets photos: upload" on storage.objects;
create policy "tunets photos: upload"
  on storage.objects for insert
  to anon, authenticated
  with check (
    bucket_id = 'photos'
    and name ~ '^users/[A-Za-z0-9]{20,40}/(catches|profile|trips)/[0-9]{10,16}\.jpg$'
  );

-- Delete a replaced / removed photo. Storage's remove() first looks the
-- object up, so it needs SELECT as well as DELETE.
drop policy if exists "tunets photos: find before delete" on storage.objects;
create policy "tunets photos: find before delete"
  on storage.objects for select
  to anon, authenticated
  using (
    bucket_id = 'photos'
    and name ~ '^users/[A-Za-z0-9]{20,40}/(catches|profile|trips)/[0-9]{10,16}\.jpg$'
  );

drop policy if exists "tunets photos: delete" on storage.objects;
create policy "tunets photos: delete"
  on storage.objects for delete
  to anon, authenticated
  using (
    bucket_id = 'photos'
    and name ~ '^users/[A-Za-z0-9]{20,40}/(catches|profile|trips)/[0-9]{10,16}\.jpg$'
  );
