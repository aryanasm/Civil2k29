-- Civil 2K29 v9.3.5 — Eligible Voters selector
-- Run once in Supabase SQL Editor before using the new build.

alter table public.eligible_voters
  add column if not exists email text;

create unique index if not exists eligible_voters_election_email_uidx
  on public.eligible_voters (election_id, lower(email))
  where email is not null;

create or replace function public.admin_set_eligible_voters(
  p_election_id uuid,
  p_emails text[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (
    select 1 from public.elections
    where id = p_election_id and status = 'draft'
  ) then
    raise exception 'Eligible voters can only be changed while election is in draft.';
  end if;

  delete from public.eligible_voters
  where election_id = p_election_id
    and coalesce(has_voted, false) = false;

  insert into public.eligible_voters (election_id, email, has_voted)
  select p_election_id, lower(trim(x)), false
  from unnest(p_emails) as x
  where lower(trim(x)) ~ '^u25ce0(0[1-9]|[1-5][0-9]|6[0-5])@ced\.svnit\.ac\.in$'
  on conflict do nothing;
end;
$$;

grant execute on function public.admin_set_eligible_voters(uuid,text[]) to anon, authenticated;

-- Allow the control center to read the saved eligible list.
drop policy if exists "Allow eligible voter list read" on public.eligible_voters;
create policy "Allow eligible voter list read"
on public.eligible_voters
for select
to anon, authenticated
using (true);
