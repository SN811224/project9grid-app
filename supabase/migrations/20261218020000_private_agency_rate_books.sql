create table public.agency_rate_books (
 owner_id uuid not null references auth.users(id) on delete cascade,
 snapshot date not null,
 code text not null,
 product_name text not null,
 category text not null,
 source_ref text not null,
 source_name text not null,
 conditions jsonb not null,
 sheets jsonb not null check(jsonb_typeof(sheets)='array' and jsonb_array_length(sheets)>0),
 cell_count int not null check(cell_count>0),
 primary key(owner_id,snapshot,code)
);
alter table public.agency_rate_books enable row level security;
revoke all on public.agency_rate_books from anon,authenticated,public;
grant select on public.agency_rate_books to authenticated;
create policy own_book_read on public.agency_rate_books for select to authenticated using (owner_id=(select auth.uid()));
