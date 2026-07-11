-- Civil 2K29 v9.3.6 — Election Security Lock
-- Run this AFTER the v9.3.5 eligible-voters SQL.

-- 1) Single source of truth for admin authorization.
create or replace function public.is_cr_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists(select 1 from public.admin_users where user_id = auth.uid())
      or exists(select 1 from public.cr_admins where user_id = auth.uid());
$$;
revoke all on function public.is_cr_admin() from public;
grant execute on function public.is_cr_admin() to authenticated;

-- 2) Election creation is now server-side and admin-only.
create or replace function public.admin_create_election(p_title text)
returns public.elections
language plpgsql
security definer
set search_path = public
as $$
declare v_row public.elections;
begin
  if auth.uid() is null or not public.is_cr_admin() then
    raise exception 'CR Admin access required';
  end if;
  if length(trim(coalesce(p_title,''))) < 3 then
    raise exception 'Election title is too short';
  end if;
  if exists(select 1 from public.elections where status in ('draft','open')) then
    raise exception 'Finish the current draft/open election first';
  end if;
  insert into public.elections(title,status)
  values(left(trim(p_title),80),'draft') returning * into v_row;
  return v_row;
end;
$$;
revoke all on function public.admin_create_election(text) from public;
grant execute on function public.admin_create_election(text) to authenticated;

-- 3) Replace eligible-voter setter with admin check + draft lock.
create or replace function public.admin_set_eligible_voters(p_election_id uuid,p_emails text[])
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.is_cr_admin() then
    raise exception 'CR Admin access required';
  end if;
  if not exists(select 1 from public.elections where id=p_election_id and status='draft') then
    raise exception 'Eligible voters can only be changed while election is in draft';
  end if;
  delete from public.eligible_voters where election_id=p_election_id and coalesce(has_voted,false)=false;
  insert into public.eligible_voters(election_id,email,has_voted)
  select p_election_id,lower(trim(x)),false
  from unnest(p_emails) x
  where lower(trim(x)) ~ '^u25ce0(0[1-9]|[1-5][0-9]|6[0-5])@ced\.svnit\.ac\.in$'
  on conflict do nothing;
end;
$$;
revoke all on function public.admin_set_eligible_voters(uuid,text[]) from public;
grant execute on function public.admin_set_eligible_voters(uuid,text[]) to authenticated;

-- 4) Lock table mutations. Reading remains available where the app needs it.
alter table public.elections enable row level security;
alter table public.candidates enable row level security;
alter table public.eligible_voters enable row level security;
alter table public.ballots enable row level security;

-- Remove the temporary wide-open policies created during testing.
drop policy if exists "Allow election creation" on public.elections;
drop policy if exists "Allow election updates" on public.elections;
drop policy if exists "Allow election reading" on public.elections;
drop policy if exists "Allow eligible voter list read" on public.eligible_voters;

-- Election/candidate data can be viewed, but direct browser writes are blocked.
create policy "Election public read" on public.elections for select to anon,authenticated using (true);
create policy "Candidate public read" on public.candidates for select to anon,authenticated using (true);

-- Control Center may read the eligible list only when logged in as CR Admin.
create policy "Eligible list admin read" on public.eligible_voters
for select to authenticated using (public.is_cr_admin());

-- A signed-in voter may read only their own eligibility row.
create policy "Voter own eligibility read" on public.eligible_voters
for select to authenticated
using (user_id = auth.uid() or lower(email)=lower(coalesce(auth.jwt()->>'email','')));

-- No direct INSERT/UPDATE/DELETE policies are created for elections, candidates,
-- eligible_voters or ballots. Sensitive changes must go through secured RPCs.

-- 5) Remove anonymous access from admin RPCs.
revoke execute on function public.admin_create_election(text) from anon;
revoke execute on function public.admin_set_eligible_voters(uuid,text[]) from anon;

-- Existing admin RPCs: revoke anon access if those signatures exist.
do $$ begin
  revoke execute on function public.admin_open_election(uuid) from anon;
exception when undefined_function then null; end $$;
do $$ begin
  revoke execute on function public.admin_close_election(uuid) from anon;
exception when undefined_function then null; end $$;
do $$ begin
  revoke execute on function public.admin_add_candidate(uuid,text) from anon;
exception when undefined_function then null; end $$;
do $$ begin
  revoke execute on function public.admin_remove_candidate(uuid,uuid) from anon;
exception when undefined_function then null; end $$;

-- 6) Harden admin RPCs already present by requiring authenticated execution only.
do $$ begin grant execute on function public.admin_open_election(uuid) to authenticated; exception when undefined_function then null; end $$;
do $$ begin grant execute on function public.admin_close_election(uuid) to authenticated; exception when undefined_function then null; end $$;
do $$ begin grant execute on function public.admin_add_candidate(uuid,text) to authenticated; exception when undefined_function then null; end $$;
do $$ begin grant execute on function public.admin_remove_candidate(uuid,uuid) to authenticated; exception when undefined_function then null; end $$;
