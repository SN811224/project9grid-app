alter table public.customers add column if not exists occupation_class smallint check (occupation_class between 1 and 6);
alter table public.policies add column if not exists occupation_class smallint check (occupation_class between 1 and 6);
