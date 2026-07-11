-- Civil 2K29 Hub V8.6 — CR-controlled password recovery
-- Run once in Supabase SQL Editor.

create table if not exists public.password_reset_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  status text not null default 'pending' check (status in ('pending','completed','cancelled')),
  requested_at timestamptz not null default now(),
  completed_at timestamptz,
  completed_by uuid references auth.users(id)
);

create unique index if not exists one_pending_password_reset_per_user
on public.password_reset_requests(user_id) where status='pending';

alter table public.password_reset_requests enable row level security;

create or replace function public.request_password_reset(p_email text)
returns void language plpgsql security definer set search_path=public,auth as $$
declare v_user_id uuid;
begin
  if p_email !~* '^u25ce0(0[1-9]|[1-5][0-9]|6[0-5])@ced\.svnit\.ac\.in$' then
    raise exception 'Use an eligible institute email.';
  end if;
  select id into v_user_id from auth.users where lower(email)=lower(trim(p_email)) limit 1;
  -- Generic success for unknown accounts prevents account enumeration.
  if v_user_id is null then return; end if;
  insert into public.password_reset_requests(user_id,email)
  values(v_user_id,lower(trim(p_email)))
  on conflict (user_id) where status='pending'
  do update set requested_at=now();
end $$;

grant execute on function public.request_password_reset(text) to anon, authenticated;

create or replace function public.admin_list_password_reset_requests()
returns table(id uuid,user_id uuid,email text,status text,requested_at timestamptz,full_name text,roll_no text)
language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from public.admin_users where admin_users.user_id=auth.uid()) then
    raise exception 'CR admin only';
  end if;
  return query
  select r.id,r.user_id,r.email,r.status,r.requested_at,m.full_name,m.roll_no
  from public.password_reset_requests r
  left join public.class_members m on m.user_id=r.user_id
  order by r.requested_at desc;
end $$;

grant execute on function public.admin_list_password_reset_requests() to authenticated;

-- Edge Function will update completed status using service role.
