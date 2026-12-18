-- Keep delivery revisions separate from the owner's display order.
alter table public.personal_gift_lists
  add column display_rank integer check (display_rank > 0),
  add column closed_with_spares boolean not null default false;

-- Apply the entire order or none of it, including on stale/foreign/duplicate IDs.
create function public.sort_personal_gifts(gift_ids uuid[], previous_ranks integer[])
returns void language plpgsql security invoker set search_path = '' as $$
declare
  affected integer;
begin
  if auth.uid() is null or cardinality(gift_ids) is null
     or cardinality(gift_ids) is distinct from cardinality(previous_ranks) then
    raise exception 'Invalid gift order';
  end if;
  update public.personal_gift_lists as g
     set display_rank = r.pos::integer
    from unnest(gift_ids) with ordinality as r(gift_id,pos)
   where g.id = r.gift_id and g.user_id = auth.uid()
     and coalesce(g.display_rank,0) = previous_ranks[r.pos::integer];
  get diagnostics affected = row_count;
  if affected <> cardinality(gift_ids) then
    raise exception 'Gift order changed, reload and retry';
  end if;
end;
$$;
revoke all on function public.sort_personal_gifts(uuid[],integer[]) from public, anon;
grant execute on function public.sort_personal_gifts(uuid[],integer[]) to authenticated;
