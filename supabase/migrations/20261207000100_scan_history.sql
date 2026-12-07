begin;

create table public.scan_history (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  label_code text not null check (label_code in
    ('bacterial_leaf_blight','blast','brown_spot','tungro','healthy')),
  confidence double precision not null check (confidence >= 0.75 and confidence <= 1),
  scanned_at timestamptz not null,
  created_at timestamptz not null default now(),
  photo_path text not null unique,
  is_simulated boolean not null default false check (not is_simulated),
  constraint own_photo_path check (
    photo_path ~ ('^' || user_id::text || '/[0-9a-f]{32}[.]png$')
  )
);
create index scan_history_owner_time_idx
  on public.scan_history(user_id, scanned_at desc, id desc);

alter table public.scan_history enable row level security;
revoke all on public.scan_history from anon, authenticated;
grant select, delete on public.scan_history to authenticated;
grant insert (label_code, confidence, scanned_at, photo_path, is_simulated)
  on public.scan_history to authenticated;
grant usage on sequence public.scan_history_id_seq to authenticated;

create policy pdp_history_select on public.scan_history
  for select to authenticated using ((select auth.uid()) = user_id);
create policy pdp_history_insert on public.scan_history
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy pdp_history_delete on public.scan_history
  for delete to authenticated using ((select auth.uid()) = user_id);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('scan-photos','scan-photos',false, 15728640, array['image/png']);

create policy pdp_photo_insert on storage.objects
  for insert to authenticated with check (
    bucket_id = 'scan-photos'
    and name ~ ('^' || (select auth.uid())::text || '/[0-9a-f]{32}[.]png$')
  );
create policy pdp_photo_select on storage.objects
  for select to authenticated using (
    bucket_id = 'scan-photos' and (storage.foldername(name))[1] = (select auth.uid())::text
  );
create policy pdp_photo_delete on storage.objects
  for delete to authenticated using (
    bucket_id = 'scan-photos' and (storage.foldername(name))[1] = (select auth.uid())::text
  );

commit;
