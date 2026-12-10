-- Grout Lines: shared high-score board
-- Paste this whole file into Supabase > SQL Editor > New query, then press Run.

create table if not exists public.scores (
  id             bigint generated always as identity primary key,
  name           text        not null check (char_length(name) between 1 and 20 and name !~ '[<>[:cntrl:]]'),
  score          integer     not null check (score between 1 and 5000),
  floor          text        not null check (floor in ('small', 'medium', 'large')),
  floors_cleared integer     not null default 0 check (floors_cleared between 0 and 200),
  created_at     timestamptz not null default now(),
  -- reject impossible scores: no single floor is worth anywhere near 150 points
  constraint plausible_score check (score <= 150 * (floors_cleared + 1))
);

create index if not exists scores_board_idx on public.scores (floor, score desc, created_at);

-- Row level security: anyone may read the board and add a score; nobody can edit or delete
-- through the game (you still can, from the Supabase Table Editor).
alter table public.scores enable row level security;

drop policy if exists "read the board" on public.scores;
create policy "read the board" on public.scores
  for select to anon, authenticated using (true);

drop policy if exists "add a score" on public.scores;
create policy "add a score" on public.scores
  for insert to anon, authenticated with check (true);

-- Players may only fill in these columns; id and created_at are set by the database.
revoke insert, update, delete on public.scores from anon, authenticated;
grant select on public.scores to anon, authenticated;
grant insert (name, score, floor, floors_cleared) on public.scores to anon, authenticated;

-- Light spam guard: at most 30 new scores per minute across everyone.
create or replace function public.scores_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.scores where created_at > now() - interval '1 minute') >= 30 then
    raise exception 'Too many scores submitted right now. Try again in a minute.';
  end if;
  new.created_at := now();
  return new;
end $$;

drop trigger if exists scores_guard on public.scores;
create trigger scores_guard before insert on public.scores
  for each row execute function public.scores_guard();
