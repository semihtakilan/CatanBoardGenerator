-- What an account founded and who it plays as are looked up when it is deleted, and
-- when the rows they point at go.

create index parties_founder on public.parties (founder);
create index players_profile on public.players (profile_id);
