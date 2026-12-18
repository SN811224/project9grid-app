create table public.crm_work_settings (
 user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
 leads jsonb not null default '{}'::jsonb check (jsonb_typeof(leads)='object'),
 alert_hour smallint not null default 9 check(alert_hour between 0 and 23)
);
create table public.crm_work_done (
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 occurrence text not null check(length(occurrence) between 1 and 150),
 marked_at timestamptz not null default now(),
 primary key(user_id,occurrence)
);
alter table public.todos add column work_kind text not null default '待辦'
 check (work_kind in ('待辦','拜訪','經營追蹤','增員面談','送禮','保單健診'));
alter table public.crm_work_settings enable row level security;
alter table public.crm_work_done enable row level security;
revoke all on public.crm_work_settings,public.crm_work_done from public,anon,authenticated;
grant select,insert,update on public.crm_work_settings to authenticated;
grant select,insert,delete on public.crm_work_done to authenticated;
create policy own_work_settings on public.crm_work_settings for all to authenticated
 using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
create policy own_work_done on public.crm_work_done for all to authenticated
 using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));

-- The same RLS rules as the signed-in contact and policy screens apply.
create or replace function public.crm_agenda(p_brief boolean default false)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare
 u uuid; cfg jsonb; hr int; out_data jsonb;
 d date:=(now() at time zone 'Asia/Taipei')::date;
 stop_date date;
begin
 u:=auth.uid();
 if u is null then raise insufficient_privilege using message='Invalid agenda access';end if;
 select leads, alert_hour into cfg, hr from public.crm_work_settings where user_id=u;
 hr:=coalesce(hr,9);
 cfg:='{"生日":[7,0],"年繳":[30,7,0],"半年繳":[14,3,0],"季繳":[7,3,0],"月繳":[3,0],"滿期":[90,30,7,0],"保單健診":[7,0],"待辦":[0]}'::jsonb||coalesce(cfg,'{}'::jsonb);
 stop_date:=d+case when p_brief then 90 else 365 end;
 with people as (
   select id,name,birthday from public.customers where user_id=u
 ), pol as (
   select p.*,c.name as cust from public.policies p join people c on c.id=p.customer_id
   where p.user_id=u and coalesce(nullif(p.policy_status,''),'有效')='有效' and p.insurer like '%安聯%'
 ), bill as (
   select p.id,p.cust,p.product_name as product,coalesce(p.payment_frequency,p.payment_method) as freq,
     coalesce(p.effective_date,p.renewal_date) as anchor,p.maturity_date as finish,
     case when p.payment_years>0 and p.payment_years<151 then (p.effective_date+make_interval(years=>p.payment_years))::date end as pay_end
     from pol p
   union all
   select r.id,p.cust,r.name,r.payment_frequency,p.effective_date,
     case when p.riders_continue_after_maturity then r.maturity_date else least(r.maturity_date,p.maturity_date) end,
     case when r.payment_term ~ '^[0-9]{1,2}(年期?)?$' and substring(r.payment_term from '^[0-9]+')::int>0
       then (p.effective_date+make_interval(years=>substring(r.payment_term from '^[0-9]+')::int))::date end
   from pol p join public.policy_riders r on r.policy_id=p.id and r.user_id=u
 ), recurring as (
   select '生日' kind,id,name as cust,''::text detail,birthday as anchor,12 stride,null::date finish,null::date pay_end
     from people where birthday is not null
   union all
   select '保單健診',id,cust,product_name,effective_date,12,maturity_date,null::date from pol where effective_date is not null
   union all
   select freq,id,cust,product,anchor,case freq when '月繳' then 1 when '季繳' then 3 when '半年繳' then 6 else 12 end,finish,pay_end
   from bill where anchor is not null and freq in ('月繳','季繳','半年繳','年繳')
 ), expanded as (
   select r.*, (anchor+make_interval(months=>n*stride))::date as due
   from recurring r cross join lateral
   generate_series(greatest(case when kind='保單健診' then 1 else 0 end,
    ((extract(year from d)::int-extract(year from anchor)::int)*12+extract(month from d)::int-extract(month from anchor)::int)/stride-1),
    ((extract(year from stop_date)::int-extract(year from anchor)::int)*12+extract(month from stop_date)::int-extract(month from anchor)::int)/stride+1) n
 ), occurrences as (
   select kind,id,cust,detail,due from expanded where due>=d and due<=stop_date
     and (finish is null or due<finish) and (pay_end is null or due<pay_end)
   union all
   select '滿期',id,cust,product_name,maturity_date from pol where maturity_date between d and stop_date
   union all
   select '滿期',r.id,p.cust,r.name,r.maturity_date from pol p join public.policy_riders r on p.id=r.policy_id and r.user_id=u
     where r.maturity_date between d and stop_date and (p.riders_continue_after_maturity or p.maturity_date is null or r.maturity_date<=p.maturity_date)
 ), events as (
   select kind||':'||id::text||':'||due::text eid,kind,cust,detail,due+make_time(hr,0,0) due_at,
     null::uuid task_id,null::uuid customer_id, false task_done,kind rule from occurrences
   union all
   select 'task:'||t.id::text,t.work_kind,c.name,t.title,t.due_at at time zone 'Asia/Taipei',t.id,t.customer_id,
     t.status='已完成','待辦'
   from public.todos t left join people c on c.id=t.customer_id
   where t.user_id=u and t.status<>'已取消' and (t.status<>'已完成' or t.completed_at>=d-30)
 ), prepared as (
   select e.*, (task_done or w.occurrence is not null) done,
    array(select distinct x::int from jsonb_array_elements_text(case when jsonb_typeof(cfg->rule)='array' then cfg->rule else '[]'::jsonb end) v(x)
       where x ~ '^[0-9]{1,2}$' and x::int<=90 order by 1) offsets
   from events e left join public.crm_work_done w on w.user_id=u and w.occurrence=e.eid
 ), items as (
   select *, (due_at::date-d = any(offsets) or (task_id is not null and (due_at is null or due_at::date<=d))) as actionable
   from prepared where cardinality(offsets)>0 or task_id is not null
 )
 select case when p_brief then jsonb_build_object('today',count(*) filter(where actionable and not done),
    'week',count(*) filter(where not done and due_at::date between d and d+6))
 else jsonb_build_object('date',d,'hour',hr,'items',coalesce(jsonb_agg(
   
      jsonb_build_object('key',eid,'kind',kind,'name',coalesce(cust,''),'detail',coalesce(detail,''),'due',due_at,
       'task',task_id,'customer',customer_id,'done',done,'today',actionable,'leads',offsets)
   order by due_at nulls first,eid),'[]'::jsonb)) end into out_data
 from items;
 return out_data;
end;$$;
revoke all on function public.crm_agenda(boolean) from public,anon,authenticated;
grant execute on function public.crm_agenda(boolean) to authenticated;
