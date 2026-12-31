-- The party on a server: profiles, parties, and what a party shares.
--
-- The phone stays the place where things are counted and drawn. The server keeps a
-- party's rows, hands out what changed since a phone last asked, and holds everyone to
-- the rules of `PartyRules` (Packages/BoardCore): a phone cannot be trusted to.
--
-- Every row a party shares carries `seq`, its place in the party's run of changes, and
-- `deleted_at`: a row that is gone stays as an empty shell, so the other phones hear of it.

-- MARK: Tables

-- One per account: the name and the face someone is offered when they join a party.
create table public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    name text not null check (char_length(name) between 1 and 40),
    -- The name of the photo's file in storage.
    photo text check (char_length(photo) <= 120),
    created_at timestamptz not null default now(),
    modified_at timestamptz not null default now()
);

create table public.parties (
    id uuid primary key default gen_random_uuid(),
    title text not null check (char_length(title) <= 60),
    -- When the founder's account goes, the party closes: as when they leave it.
    founder uuid not null references public.profiles (id) on delete cascade,
    -- What the link carries. Whoever has it can join.
    invite text not null unique,
    -- The number of the party's latest change.
    seq bigint not null default 0,
    created_at timestamptz not null default now()
);

create table public.members (
    party_id uuid not null references public.parties (id) on delete cascade,
    profile_id uuid not null references public.profiles (id) on delete cascade,
    joined_at timestamptz not null default now(),
    primary key (party_id, profile_id)
);

create index members_profile on public.members (profile_id);

-- Someone on the party's roster. With a profile they are a member's own player;
-- without one a guest, whom anyone in the party may change.
create table public.players (
    party_id uuid not null references public.parties (id) on delete cascade,
    -- The lasting id the phones gave them.
    id text not null check (char_length(id) between 8 and 64),
    profile_id uuid references public.profiles (id) on delete set null,
    name text not null check (char_length(name) <= 40),
    photo text check (char_length(photo) <= 120),
    created_at timestamptz not null,
    modified_at timestamptz not null default now(),
    seq bigint not null default 0,
    deleted_at timestamptz,
    primary key (party_id, id)
);

-- A member has one player in a party.
create unique index players_one_each on public.players (party_id, profile_id)
    where profile_id is not null and deleted_at is null;
create index players_changes on public.players (party_id, seq);

-- One game night.
create table public.memories (
    party_id uuid not null references public.parties (id) on delete cascade,
    id text not null check (char_length(id) between 8 and 64),
    -- Who added it. Null where nobody is known: then anyone in the party may change it.
    author_id uuid references public.profiles (id) on delete set null,
    author_name text not null default '' check (char_length(author_name) <= 40),
    date timestamptz not null,
    -- The table by name, as it was called that night, and the players' ids beside the names.
    winner text not null check (char_length(winner) <= 40),
    winner_id text check (char_length(winner_id) <= 64),
    players text[] check (cardinality(players) <= 40),
    player_ids text[] check (cardinality(player_ids) <= 40),
    title text not null default '' check (char_length(title) <= 200),
    note text not null default '' check (char_length(note) <= 4000),
    -- The names of the photo's files in storage: the whole picture and the small one.
    photo text check (char_length(photo) <= 120),
    thumb text check (char_length(thumb) <= 120),
    board jsonb check (pg_column_size(board) <= 16384),
    game text check (char_length(game) <= 60),
    scores jsonb check (pg_column_size(scores) <= 65536),
    created_at timestamptz not null,
    modified_at timestamptz not null default now(),
    seq bigint not null default 0,
    deleted_at timestamptz,
    primary key (party_id, id)
);

create index memories_changes on public.memories (party_id, seq);
create index memories_author on public.memories (author_id);

-- A few words under a memory.
create table public.comments (
    party_id uuid not null references public.parties (id) on delete cascade,
    id text not null check (char_length(id) between 8 and 64),
    memory_id text not null,
    author_id uuid references public.profiles (id) on delete set null,
    author_name text not null default '' check (char_length(author_name) <= 40),
    text text not null check (char_length(text) <= 500),
    created_at timestamptz not null,
    seq bigint not null default 0,
    deleted_at timestamptz,
    primary key (party_id, id),
    foreign key (party_id, memory_id) references public.memories (party_id, id) on delete cascade
);

create index comments_changes on public.comments (party_id, seq);
create index comments_memory on public.comments (party_id, memory_id);
create index comments_author on public.comments (author_id);

-- MARK: The run of changes

-- Gives a row the party's next number. The party's own row is locked while it counts,
-- so two phones writing at once get their numbers one after the other, and a number is
-- never seen before the ones below it: a phone that asks for "everything after 41"
-- cannot miss a 40 that was still on its way.
create function public.stamp() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_op = 'UPDATE' and (new.id is distinct from old.id or new.party_id is distinct from old.party_id) then
        raise exception 'A row keeps its id and its party' using errcode = '23514';
    end if;
    update public.parties set seq = seq + 1 where id = new.party_id returning seq into new.seq;
    if not found then
        -- The party is being closed under this row: it goes with it.
        if tg_op = 'UPDATE' then new.seq := old.seq; end if;
    end if;
    return new;
end $$;

create trigger stamp before insert or update on public.players for each row execute function public.stamp();
create trigger stamp before insert or update on public.memories for each row execute function public.stamp();
create trigger stamp before insert or update on public.comments for each row execute function public.stamp();

-- MARK: Rows that are gone

-- A member's own player is not removed while they are in the party: memories and
-- comments point at it. A removed guest leaves nothing but the shell.
create function public.player_gone() returns trigger
language plpgsql set search_path = '' as $$
begin
    if new.profile_id is not null then
        raise exception 'A member''s own player stays while they are in the party' using errcode = '23514';
    end if;
    new.name := '';
    new.photo := null;
    return new;
end $$;

create trigger gone before update on public.players for each row
    when (new.deleted_at is not null and old.deleted_at is null) execute function public.player_gone();

create function public.memory_gone() returns trigger
language plpgsql set search_path = '' as $$
begin
    new.winner := '';
    new.winner_id := null;
    new.players := null;
    new.player_ids := null;
    new.title := '';
    new.note := '';
    new.photo := null;
    new.thumb := null;
    new.board := null;
    new.game := null;
    new.scores := null;
    return new;
end $$;

create trigger gone before update on public.memories for each row
    when (new.deleted_at is not null and old.deleted_at is null) execute function public.memory_gone();

-- Its comments go with a memory, whoever wrote them.
create function public.memory_took_comments() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    update public.comments set deleted_at = new.deleted_at
    where party_id = new.party_id and memory_id = new.id and deleted_at is null;
    return null;
end $$;

create trigger took_comments after update on public.memories for each row
    when (new.deleted_at is not null and old.deleted_at is null) execute function public.memory_took_comments();

-- A comment is written once: after that it can only go.
create function public.comment_kept() returns trigger
language plpgsql set search_path = '' as $$
begin
    if new.memory_id is distinct from old.memory_id then
        raise exception 'A comment stays under its memory' using errcode = '23514';
    end if;
    if new.deleted_at is not null then
        new.text := '';
    elsif old.deleted_at is null and new.text is distinct from old.text then
        raise exception 'A comment is not rewritten' using errcode = '23514';
    end if;
    return new;
end $$;

create trigger kept before update on public.comments for each row execute function public.comment_kept();

-- MARK: Who may do what

create function public.is_member(party uuid) returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (select 1 from public.members where party_id = party and profile_id = (select auth.uid()))
$$;

create function public.is_founder(party uuid) returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (select 1 from public.parties where id = party and founder = (select auth.uid()))
$$;

alter table public.profiles enable row level security;
alter table public.parties enable row level security;
alter table public.members enable row level security;
alter table public.players enable row level security;
alter table public.memories enable row level security;
alter table public.comments enable row level security;

-- A profile is its owner's alone. The others see the player it became in their party.
create policy own_read on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy own_insert on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy own_update on public.profiles for update to authenticated
    using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- Parties and their members are read by the members. They change through the functions below.
create policy member_read on public.parties for select to authenticated using (public.is_member(id));
create policy member_read on public.members for select to authenticated using (public.is_member(party_id));

-- `PartyRules.canChangePlayer`: a member's own player is theirs alone, a guest is
-- anyone's. Taking a guest as one's own is such a change; nobody is made someone else's.
create policy member_read on public.players for select to authenticated using (public.is_member(party_id));
create policy member_insert on public.players for insert to authenticated
    with check (public.is_member(party_id) and (profile_id is null or profile_id = (select auth.uid())));
create policy member_update on public.players for update to authenticated
    using (public.is_member(party_id) and (profile_id is null or profile_id = (select auth.uid())))
    with check (public.is_member(party_id) and (profile_id is null or profile_id = (select auth.uid())));

-- `PartyRules.canChangeMemory`: changed and removed by whoever added it; one without a
-- known author is open to everyone. Nobody writes in another member's name. Only the
-- founder adds a memory without an author: that is how a party from before comes over,
-- and its members then put their names back on what they wrote.
create policy member_read on public.memories for select to authenticated using (public.is_member(party_id));
create policy member_insert on public.memories for insert to authenticated
    with check (public.is_member(party_id)
        and (author_id = (select auth.uid()) or (author_id is null and public.is_founder(party_id))));
create policy member_update on public.memories for update to authenticated
    using (public.is_member(party_id) and (author_id is null or author_id = (select auth.uid())))
    with check (public.is_member(party_id) and (author_id is null or author_id = (select auth.uid())));

-- `PartyRules.canDeleteComment`: removed by whoever wrote it.
create policy member_read on public.comments for select to authenticated using (public.is_member(party_id));
create policy member_insert on public.comments for insert to authenticated
    with check (public.is_member(party_id)
        and (author_id = (select auth.uid()) or (author_id is null and public.is_founder(party_id))));
create policy member_update on public.comments for update to authenticated
    using (public.is_member(party_id) and (author_id is null or author_id = (select auth.uid())))
    with check (public.is_member(party_id) and (author_id is null or author_id = (select auth.uid())));

-- Nothing for someone who is not signed in, and no row is ever deleted by a phone.
revoke all on public.profiles, public.parties, public.members, public.players, public.memories, public.comments
    from public, anon, authenticated;
grant select, insert, update on public.profiles, public.players, public.memories, public.comments to authenticated;
grant select on public.parties, public.members to authenticated;

-- MARK: What a phone asks for

-- What changed in a party after change number `since`: at most 200 changes a call,
-- `upto` says how far this answer goes and `seq` where the party stands. Null for
-- someone who is not in the party, or when it is closed.
create function public.changes(party uuid, since bigint) returns jsonb
language sql stable set search_path = '' as $$
    select jsonb_build_object(
        'seq', p.seq,
        'upto', least(p.seq, since + 200),
        'players', coalesce((select jsonb_agg(to_jsonb(x) order by x.seq) from public.players x
            where x.party_id = p.id and x.seq > since and x.seq <= since + 200), '[]'::jsonb),
        'memories', coalesce((select jsonb_agg(to_jsonb(x) order by x.seq) from public.memories x
            where x.party_id = p.id and x.seq > since and x.seq <= since + 200), '[]'::jsonb),
        'comments', coalesce((select jsonb_agg(to_jsonb(x) order by x.seq) from public.comments x
            where x.party_id = p.id and x.seq > since and x.seq <= since + 200), '[]'::jsonb))
    from public.parties p where p.id = party
$$;

-- Founds a party. Its founder is its first member.
create function public.create_party(title text) returns public.parties
language plpgsql security definer set search_path = '' as $$
declare
    me uuid := auth.uid();
    made public.parties;
begin
    if me is null then raise exception 'Not signed in' using errcode = '28000'; end if;
    if (select count(*) from public.parties where founder = me) >= 5 then
        raise exception 'Too many parties' using errcode = '53400';
    end if;
    insert into public.parties (title, founder, invite)
    values (left(btrim(title), 60), me, replace(gen_random_uuid()::text, '-', ''))
    returning * into made;
    insert into public.members (party_id, profile_id) values (made.id, me);
    return made;
end $$;

-- Joins the party an invitation link leads to. Joining again changes nothing.
create function public.join_party(token text) returns public.parties
language plpgsql security definer set search_path = '' as $$
declare
    me uuid := auth.uid();
    found public.parties;
begin
    if me is null then raise exception 'Not signed in' using errcode = '28000'; end if;
    select * into found from public.parties where invite = token for update;
    if found.id is null then raise exception 'No such invitation' using errcode = 'P0002'; end if;
    if not exists (select 1 from public.members where party_id = found.id and profile_id = me) then
        -- As many members as a roster holds players.
        if (select count(*) from public.members where party_id = found.id) >= 20 then
            raise exception 'The party is full' using errcode = '53400';
        end if;
        insert into public.members (party_id, profile_id) values (found.id, me);
    end if;
    return found;
end $$;

-- A new link; the old one stops working. The founder's to do.
create function public.renew_invite(party uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
    token text := replace(gen_random_uuid()::text, '-', '');
begin
    update public.parties set invite = token where id = party and founder = auth.uid();
    if not found then raise exception 'Only the founder renews the link' using errcode = '42501'; end if;
    return token;
end $$;

-- A member leaves, or the founder takes one out. Their player stays on the roster as
-- a guest. When the founder leaves, the party closes for everyone.
create function public.remove_member(party uuid, member uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
    me uuid := auth.uid();
    owner uuid;
begin
    select founder into owner from public.parties where id = party for update;
    if owner is null or me is null or (me <> owner and me <> member) then
        raise exception 'Only the founder takes a member out' using errcode = '42501';
    end if;
    if member = owner then
        delete from public.parties where id = party;
        return;
    end if;
    update public.players set profile_id = null, modified_at = now() where party_id = party and profile_id = member;
    delete from public.members where party_id = party and profile_id = member;
end $$;

-- Removes the account and what it wrote: the parties it founded close, its memories
-- and comments in other parties go, its players stay behind as guests.
create function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
    me uuid := auth.uid();
begin
    if me is null then raise exception 'Not signed in' using errcode = '28000'; end if;
    delete from public.parties where founder = me;
    update public.memories set deleted_at = now() where author_id = me and deleted_at is null;
    update public.comments set deleted_at = now() where author_id = me and deleted_at is null;
    update public.players set profile_id = null, modified_at = now() where profile_id = me;
    delete from public.members where profile_id = me;
    delete from auth.users where id = me;
end $$;

revoke all on function public.stamp(), public.player_gone(), public.memory_gone(), public.memory_took_comments(),
    public.comment_kept() from public, anon, authenticated;
revoke all on function public.is_member(uuid), public.is_founder(uuid), public.changes(uuid, bigint),
    public.create_party(text), public.join_party(text), public.renew_invite(uuid),
    public.remove_member(uuid, uuid), public.delete_account() from public, anon;
grant execute on function public.is_member(uuid), public.is_founder(uuid), public.changes(uuid, bigint),
    public.create_party(text), public.join_party(text), public.renew_invite(uuid),
    public.remove_member(uuid, uuid), public.delete_account() to authenticated;
