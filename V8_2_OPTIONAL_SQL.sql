-- Civil 2K29 Hub V8.2 optional news upgrade
-- Run once in Supabase SQL Editor.

alter table public.news
add column if not exists is_pinned boolean not null default false;

-- Ensure realtime can publish changes from news.
do $$
begin
  alter publication supabase_realtime add table public.news;
exception
  when duplicate_object then null;
end $$;
