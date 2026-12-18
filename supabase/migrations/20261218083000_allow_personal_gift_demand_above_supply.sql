-- Names and planned units may exceed supply. Count only recorded handoffs.
create function public.personal_gift_sent_units(items jsonb)
returns bigint language sql immutable strict security invoker set search_path = '' as $$
  select coalesce(sum((item->>'qty')::integer),0)
  from jsonb_array_elements(items) as r(item)
  where item->>'sent' is not null
$$;
revoke all on function public.personal_gift_sent_units(jsonb) from public,anon;
grant execute on function public.personal_gift_sent_units(jsonb) to authenticated;
alter table public.personal_gift_lists
  drop constraint personal_gift_lists_capacity,
  add constraint personal_gift_lists_delivery_capacity check (
    total_quantity is null or
    (total_quantity>=0 and public.personal_gift_sent_units(recipients)<=total_quantity)
  );
