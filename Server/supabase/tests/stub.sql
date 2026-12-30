-- What a Supabase project has before the first migration, as far as the rules lean on
-- it: the roles a request runs as, the table of accounts, and `auth.uid()`. Only for
-- the tests on a plain local Postgres; a real project brings all of this itself.

create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

grant usage on schema public to anon, authenticated, service_role;
-- A project hands every new table and function to these roles unless told otherwise.
-- The migration has to take back what it does not mean to give.
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;

create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create table auth.users (id uuid primary key);

create function auth.uid() returns uuid language sql stable as $$
    select coalesce(
        nullif(current_setting('request.jwt.claim.sub', true), ''),
        (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
    )::uuid
$$;

-- The tests' own words.
create schema test;
grant usage on schema test to anon, authenticated;

-- The rest of the transaction runs as this account, the way a signed-in phone's
-- request does. Null is nobody: a request without a session.
create function test.as(account uuid) returns void language plpgsql as $$
begin
    perform set_config('role', case when account is null then 'anon' else 'authenticated' end, true);
    perform set_config('request.jwt.claims', case when account is null then '' else jsonb_build_object('sub', account)::text end, true);
end $$;

create function test.ok(holds boolean, what text) returns void language plpgsql as $$
begin
    if holds is not true then raise exception 'FAILED: %', what; end if;
    raise info '  ok  %', what;
end $$;

create function test.same(got anyelement, wanted anyelement, what text) returns void language plpgsql as $$
begin
    if got is distinct from wanted then raise exception 'FAILED: % (got %, wanted %)', what, got, wanted; end if;
    raise info '  ok  %', what;
end $$;

-- The statement must be refused: by a rule, a check or a missing right.
create function test.refused(statement text, what text) returns void language plpgsql as $$
begin
    begin
        execute statement;
    exception when others then
        raise info '  ok  % (%)', what, sqlerrm;
        return;
    end;
    raise exception 'FAILED: % (it went through)', what;
end $$;

-- How many rows the statement changed. A change the rules hide a row from changes none.
create function test.changed(statement text) returns bigint language plpgsql as $$
declare rows bigint;
begin
    execute statement;
    get diagnostics rows = row_count;
    return rows;
end $$;

grant execute on all functions in schema test to anon, authenticated;
