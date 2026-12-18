-- A total is optional for existing lists. It counts allocated units whether handed out or not.
create function public.gift_allocated_units(items jsonb)
returns bigint language sql immutable strict set search_path = '' as $$
  select coalesce(sum((item->>'qty')::integer),0)
  from jsonb_array_elements(items) as r(item)
$$;
revoke all on function public.gift_allocated_units(jsonb) from public,anon;
grant execute on function public.gift_allocated_units(jsonb) to authenticated;

alter table public.personal_gift_lists
  add column total_quantity integer,
  drop constraint personal_gift_lists_recipients_check,
  add constraint personal_gift_lists_recipients_check check (
    jsonb_typeof(recipients)='array' and
    (jsonb_array_length(recipients)>0 or total_quantity is not null)
  ),
  add constraint personal_gift_lists_capacity check (
    total_quantity is null or
    (total_quantity>0 and public.gift_allocated_units(recipients)<=total_quantity)
  );
