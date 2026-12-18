alter table public.customers add column if not exists rating_sex text check(rating_sex in ('男','女'));
alter table public.policies add column if not exists quote_profile jsonb;
create table public.waiver_estimates(
 owner_id uuid not null references auth.users(id) on delete cascade,
 code text not null check(code in ('WPS1','WPD1')),
 sex text not null check(sex in ('男','女')),
 age smallint not null,term smallint not null,per_10000 numeric not null check(per_10000>0),
 primary key(owner_id,code,sex,age,term)
);
alter table public.waiver_estimates enable row level security;
revoke all on public.waiver_estimates from public,anon,authenticated;
grant select on public.waiver_estimates to authenticated;
create policy read_own_estimates on public.waiver_estimates for select to authenticated using (owner_id=(select auth.uid()));
