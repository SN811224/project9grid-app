-- Each occasion owns a snapshot of its selected recipients. Never touches holiday progress.
create table public.personal_gift_lists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  gift_name text not null check (btrim(gift_name) <> ''),
  gift_date date not null,
  note text not null default '',
  recipients jsonb not null check (jsonb_typeof(recipients)='array' and jsonb_array_length(recipients)>0),
  revision bigint not null default 1 check (revision > 0),
  created_at timestamptz not null default now()
);
create index personal_gifts_by_owner on public.personal_gift_lists(user_id,gift_date desc,created_at desc);
alter table public.personal_gift_lists enable row level security;
revoke all on public.personal_gift_lists from public,anon,authenticated;
grant select,insert,update,delete on public.personal_gift_lists to authenticated;
create policy personal_gifts_owner on public.personal_gift_lists for all to authenticated
  using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
