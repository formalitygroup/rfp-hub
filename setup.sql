-- PMA RFP hub: database setup
-- Run once in the Supabase SQL editor (Project > SQL editor > New query > paste > Run).
-- Safe to re-run: it only creates what is missing and replaces functions and policies.
-- After this, run your RFP's seed file (kept outside this repo) to add the people and items.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
create table if not exists public.settings (
  key   text primary key,
  value text
);
insert into public.settings (key, value) values
  ('allowed_domains', 'pmaglobal.co'),
  ('rfp_title', 'RFP'),
  ('client', ''),
  ('due_date', null)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- People
-- ---------------------------------------------------------------------------
create table if not exists public.members (
  email      text primary key,
  name       text,
  role       text not null default 'editor' check (role in ('editor', 'admin', 'approver')),
  active     boolean not null default true,
  last_seen  timestamptz,
  added_by   text,
  created_at timestamptz not null default now()
);

-- Roles: editor, admin, approver (Tia) and owner (runs the hub). Re-runnable.
alter table public.members drop constraint if exists members_role_check;
alter table public.members add constraint members_role_check check (role in ('editor', 'admin', 'approver', 'owner'));

create or replace function public.me() returns text
language sql stable as $$
  select lower(coalesce(auth.jwt() ->> 'email', ''))
$$;

create or replace function public.email_allowed(e text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from unnest(string_to_array(coalesce((select value from settings where key = 'allowed_domains'), ''), ',')) d
    where lower(e) like '%@' || lower(trim(d))
  )
$$;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from members
  where email = public.me() and active and public.email_allowed(public.me())
$$;

create or replace function public.is_member() returns boolean
language sql stable as $$ select public.my_role() is not null $$;

create or replace function public.is_admin() returns boolean
language sql stable as $$ select public.my_role() in ('admin', 'approver', 'owner') $$;

create or replace function public.is_owner() returns boolean
language sql stable as $$ select public.my_role() = 'owner' $$;

create or replace function public.is_approver() returns boolean
language sql stable as $$ select public.my_role() = 'approver' $$;

-- Who can change whom. Only an approver or the owner can make or remove an approver,
-- and only the owner can make or remove an owner.
create or replace function public.members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op in ('INSERT', 'UPDATE') then
    new.email := lower(trim(new.email));
    if not public.email_allowed(new.email) then
      raise exception 'Only % addresses can be added', (select value from settings where key = 'allowed_domains');
    end if;
  end if;

  -- Setup scripts run as the database owner with no signed-in user: allow them.
  if public.me() = '' then
    return coalesce(new, old);
  end if;

  if tg_op = 'UPDATE' and new.email = public.me()
     and new.role is not distinct from old.role and new.active is not distinct from old.active
     and new.email = old.email then
    return new;  -- your own name and last seen
  end if;

  if not public.is_admin() then
    raise exception 'Only an admin can change the team';
  end if;

  if (tg_op = 'INSERT' and new.role = 'owner')
     or (tg_op = 'UPDATE' and (new.role = 'owner' or old.role = 'owner') and new.role is distinct from old.role)
     or (tg_op = 'DELETE' and old.role = 'owner') then
    if not public.is_owner() then
      raise exception 'Only the owner can change who owns the hub';
    end if;
  end if;

  if (tg_op = 'INSERT' and new.role = 'approver')
     or (tg_op = 'UPDATE' and (new.role = 'approver' or old.role = 'approver') and new.role is distinct from old.role)
     or (tg_op = 'DELETE' and old.role = 'approver') then
    if not (public.is_approver() or public.is_owner()) then
      raise exception 'Only the approver or the owner can change who approves';
    end if;
  end if;

  if tg_op = 'INSERT' then
    new.added_by := public.me();
  end if;
  return coalesce(new, old);
end $$;

drop trigger if exists members_guard on public.members;
create trigger members_guard before insert or update or delete on public.members
  for each row execute function public.members_guard();

-- Called by the site after sign-in: records the name Microsoft gives and the visit.
create or replace function public.touch_me() returns json
language plpgsql security definer set search_path = public as $$
declare
  m members;
  n text := nullif(coalesce(auth.jwt() -> 'user_metadata' ->> 'full_name', auth.jwt() -> 'user_metadata' ->> 'name'), '');
begin
  update members set last_seen = now(), name = coalesce(name, n)
  where email = public.me() and active and public.email_allowed(email)
  returning * into m;
  if m.email is null then
    return json_build_object('member', false, 'email', public.me());
  end if;
  return json_build_object('member', true, 'email', m.email, 'name', m.name, 'role', m.role);
end $$;

-- ---------------------------------------------------------------------------
-- RFP items: every question, requirement, rate line, data tab and attachment
-- ---------------------------------------------------------------------------
create table if not exists public.items (
  id             bigint generated always as identity primary key,
  ref            text not null unique,
  type           text not null check (type in ('Question', 'Requirement', 'Rate', 'Data', 'Attachment')),
  section        text,
  item           text not null,
  guidance       text,
  priority       text,
  where_goes     text,
  sort           integer not null default 0,
  owner          text references public.members (email) on update cascade on delete set null,
  due            date,
  status         text not null default 'not_started'
                 check (status in ('not_started', 'drafting', 'for_approval', 'changes_requested', 'approved')),
  response       text,
  compliance     text check (compliance in ('Comply', 'Partially comply', 'Do not comply')),
  rate_aud       numeric,
  rate_nzd       numeric,
  attachment_ref text,
  notes          text,
  approved_by    text,
  approved_at    timestamptz,
  updated_by     text,
  updated_at     timestamptz not null default now(),
  created_at     timestamptz not null default now()
);
create index if not exists items_status on public.items (status);
create index if not exists items_owner on public.items (owner);

create table if not exists public.activity (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor      text,
  item_id    bigint references public.items (id) on delete cascade,
  action     text not null,
  detail     text,
  snapshot   jsonb
);
create index if not exists activity_item on public.activity (item_id, at desc);
create index if not exists activity_at on public.activity (at desc);

create or replace function public.item_snapshot(i public.items) returns jsonb
language sql immutable as $$
  select jsonb_build_object('response', i.response, 'compliance', i.compliance,
    'rate_aud', i.rate_aud, 'rate_nzd', i.rate_nzd, 'attachment_ref', i.attachment_ref)
$$;

-- The approval rules live here, in the database, so the site can't get around them.
create or replace function public.items_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  content_changed boolean;
  setup boolean := public.me() = '';
begin
  if tg_op = 'INSERT' then
    if not setup and not public.is_admin() then
      raise exception 'Only an admin can add items';
    end if;
    if new.status = 'approved' and not setup then
      raise exception 'New items cannot start approved';
    end if;
    new.updated_by := nullif(public.me(), '');
    return new;
  end if;

  if setup then
    return new;
  end if;

  if (new.ref, new.type, new.section, new.item, new.guidance, new.priority, new.where_goes, new.sort)
     is distinct from (old.ref, old.type, old.section, old.item, old.guidance, old.priority, old.where_goes, old.sort)
     and not public.is_admin() then
    raise exception 'Only an admin can change what an item asks';
  end if;

  content_changed := public.item_snapshot(new) is distinct from public.item_snapshot(old);

  -- Approving and sending back belong to the approver alone.
  if new.status in ('approved', 'changes_requested') and new.status is distinct from old.status
     and not public.is_approver() then
    raise exception 'Only the approver can approve or send back an item';
  end if;

  -- An approved answer that changes is no longer approved, whoever changes it.
  if old.status = 'approved' and new.status = 'approved' and content_changed then
    new.status := 'drafting';
  end if;

  if new.status = 'approved' and old.status is distinct from 'approved' then
    new.approved_by := public.me();
    new.approved_at := now();
  elsif new.status = 'approved' then
    new.approved_by := old.approved_by;
    new.approved_at := old.approved_at;
  else
    new.approved_by := null;
    new.approved_at := null;
  end if;

  -- Typing into a blank item starts the draft.
  if old.status = 'not_started' and new.status = 'not_started' and content_changed then
    new.status := 'drafting';
  end if;

  new.updated_by := public.me();
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists items_guard on public.items;
create trigger items_guard before insert or update on public.items
  for each row execute function public.items_guard();

create or replace function public.items_log() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  who text := nullif(public.me(), '');
begin
  if who is null then return new; end if;
  if new.status is distinct from old.status then
    insert into activity (actor, item_id, action, detail, snapshot)
    values (who, new.id, 'status', old.status || '>' || new.status,
            case when new.status in ('for_approval', 'approved') then public.item_snapshot(new) end);
  elsif public.item_snapshot(new) is distinct from public.item_snapshot(old) then
    -- One entry per person per item per 10 minutes, so typing doesn't flood the feed.
    if not exists (select 1 from activity where item_id = new.id and actor = who and action = 'edit'
                   and at > now() - interval '10 minutes') then
      insert into activity (actor, item_id, action) values (who, new.id, 'edit');
    end if;
  end if;
  if new.owner is distinct from old.owner then
    insert into activity (actor, item_id, action, detail) values (who, new.id, 'owner', new.owner);
  end if;
  if new.due is distinct from old.due then
    insert into activity (actor, item_id, action, detail) values (who, new.id, 'due', new.due::text);
  end if;
  return new;
end $$;

drop trigger if exists items_log on public.items;
create trigger items_log after update on public.items
  for each row execute function public.items_log();

-- ---------------------------------------------------------------------------
-- Comments
-- ---------------------------------------------------------------------------
create table if not exists public.comments (
  id         bigint generated always as identity primary key,
  item_id    bigint not null references public.items (id) on delete cascade,
  author     text not null default public.me(),
  body       text not null check (length(trim(body)) > 0),
  created_at timestamptz not null default now()
);
create index if not exists comments_item on public.comments (item_id, created_at);

create or replace function public.comments_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.author := public.me();
  insert into activity (actor, item_id, action, detail) values (new.author, new.item_id, 'comment', left(new.body, 140));
  return new;
end $$;
drop trigger if exists comments_log on public.comments;
create trigger comments_log before insert on public.comments
  for each row execute function public.comments_log();

-- ---------------------------------------------------------------------------
-- Documents (files live in the private storage bucket rfp-docs)
-- ---------------------------------------------------------------------------
create table if not exists public.documents (
  id          bigint generated always as identity primary key,
  name        text not null,
  path        text not null unique,
  size        bigint,
  mime        text,
  category    text,
  notes       text,
  uploaded_by text not null default public.me(),
  created_at  timestamptz not null default now()
);

create table if not exists public.doc_links (
  document_id bigint not null references public.documents (id) on delete cascade,
  item_id     bigint not null references public.items (id) on delete cascade,
  primary key (document_id, item_id)
);

create or replace function public.documents_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.uploaded_by := public.me();
  insert into activity (actor, action, detail) values (new.uploaded_by, 'upload', new.name);
  return new;
end $$;
drop trigger if exists documents_log on public.documents;
create trigger documents_log before insert on public.documents
  for each row execute function public.documents_log();

-- ---------------------------------------------------------------------------
-- Issues and key dates
-- ---------------------------------------------------------------------------
create table if not exists public.issues (
  id         bigint generated always as identity primary key,
  title      text not null,
  detail     text,
  affects    text,
  action     text,
  owner      text references public.members (email) on update cascade on delete set null,
  status     text not null default 'Open' check (status in ('Open', 'Resolved', 'Note')),
  sort       integer not null default 0,
  created_by text default public.me(),
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.key_dates (
  id      bigint generated always as identity primary key,
  on_date date,
  on_text text,
  label   text not null,
  source  text,
  sort    integer not null default 0
);

-- ---------------------------------------------------------------------------
-- Pricing grids: storage positions (tab 6) and delivery matrix (tab 14)
-- Each row belongs to an item (item_ref). Any change to a row takes that item's approval away.
-- ---------------------------------------------------------------------------
create table if not exists public.grid_rows (
  id         bigint generated always as identity primary key,
  grid       text not null check (grid in ('positions', 'matrix')),
  key        text not null,                 -- matches column A of the client's tab
  item_ref   text not null,
  sort       integer not null default 0,
  info       jsonb not null default '{}',   -- the client's data, read only
  vals       jsonb not null default '{}',   -- our answers
  updated_by text,
  updated_at timestamptz not null default now(),
  unique (grid, key)
);

create or replace function public.grid_fields(g text) returns text[]
language sql immutable as $$
  select case g when 'positions' then array['pallet','floor','bins','comment']
                else array['b1','b2','b3','b4','b5','b6','b7','carrier'] end
$$;

create or replace function public.grid_touched(ref text, what text) returns void
language plpgsql security definer set search_path = public as $$
declare it items;
begin
  select * into it from items where items.ref = grid_touched.ref;
  if it.id is null then return; end if;
  -- Typing starts the draft; any change to an approved grid takes the approval away.
  if it.status in ('approved', 'not_started') then
    update items set status = 'drafting' where id = it.id;
  end if;
  if not exists (select 1 from activity where item_id = it.id and actor = public.me() and action = 'edit'
                 and at > now() - interval '10 minutes') then
    insert into activity (actor, item_id, action, detail) values (public.me(), it.id, 'edit', what);
  end if;
end $$;

create or replace function public.set_grid_value(row_id bigint, field text, value text) returns public.grid_rows
language plpgsql security definer set search_path = public as $$
declare r grid_rows; v text := nullif(trim(coalesce(value, '')), '');
begin
  if not public.is_member() then raise exception 'You are not on the team for this hub'; end if;
  select * into r from grid_rows where id = row_id for update;
  if r.id is null then raise exception 'That row no longer exists'; end if;
  if not field = any(public.grid_fields(r.grid)) then raise exception 'Unknown field %', field; end if;
  if v is null then
    r.vals := r.vals - field;
  elsif field in ('comment', 'carrier') then
    r.vals := jsonb_set(r.vals, array[field], to_jsonb(v));
  else
    begin
      r.vals := jsonb_set(r.vals, array[field], to_jsonb(replace(replace(v, '$', ''), ',', '')::numeric));
    exception when others then
      raise exception 'Enter a number';
    end;
  end if;
  update grid_rows set vals = r.vals, updated_by = public.me(), updated_at = now() where id = row_id returning * into r;
  perform public.grid_touched(r.item_ref, r.key);
  return r;
end $$;

-- Many grid cells at once, for template uploads. All or nothing.
create or replace function public.set_grid_values(changes jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare c jsonb; n integer := 0; k text;
begin
  for c in select * from jsonb_array_elements(changes) loop
    begin
      perform public.set_grid_value((c ->> 'row_id')::bigint, c ->> 'field', c ->> 'value');
    exception when others then
      select key into k from grid_rows where id = (c ->> 'row_id')::bigint;
      raise exception '%: %', coalesce(k, 'Row'), sqlerrm;
    end;
    n := n + 1;
  end loop;
  return n;
end $$;

-- Fills blank storage rows with the client's own estimate, as a starting point.
create or replace function public.copy_estimate() returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not public.is_member() then raise exception 'You are not on the team for this hub'; end if;
  update grid_rows set
    vals = vals || jsonb_strip_nulls(jsonb_build_object('pallet', info -> 'est_pallet', 'floor', info -> 'est_floor', 'bins', info -> 'est_bins')),
    updated_by = public.me(), updated_at = now()
  where grid = 'positions' and not (vals ? 'pallet' or vals ? 'floor' or vals ? 'bins');
  get diagnostics n = row_count;
  if n > 0 then
    perform public.grid_touched((select item_ref from grid_rows where grid = 'positions' limit 1), 'Copied the client estimate');
  end if;
  return n;
end $$;

alter table public.grid_rows enable row level security;
drop policy if exists grid_rows_read on public.grid_rows;
create policy grid_rows_read on public.grid_rows for select to authenticated using (public.is_member());

-- ---------------------------------------------------------------------------
-- Template uploads waiting for the approver's review
-- rows: [{ label, tid, isNew, patch, from, result }], result is 'applied' or 'not_applied' once reviewed
-- ---------------------------------------------------------------------------
create table if not exists public.uploads (
  id           bigint generated always as identity primary key,
  template     text not null,
  file_name    text,
  note         text,
  rows         jsonb not null,
  change_count integer not null default 0,
  status       text not null default 'pending' check (status in ('pending', 'applied', 'partly_applied', 'rejected', 'withdrawn')),
  submitted_by text not null default public.me(),
  submitted_at timestamptz not null default now(),
  reviewed_by  text,
  reviewed_at  timestamptz,
  review_note  text
);
create index if not exists uploads_status on public.uploads (status, submitted_at desc);

create or replace function public.uploads_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.submitted_by := public.me();
    new.submitted_at := now();
    if new.status <> 'pending' then
      if not (public.is_approver() or public.is_owner()) then raise exception 'Uploads go to the approver for review'; end if;
      new.reviewed_by := public.me(); new.reviewed_at := now();
    end if;
    insert into activity (actor, action, detail) values (public.me(),
      case when new.status = 'pending' then 'upload_sent' else 'upload_saved' end,
      new.template || '|' || new.change_count);
    return new;
  end if;
  if old.status <> 'pending' then raise exception 'This upload has already been dealt with'; end if;
  if new.status = 'withdrawn' then
    if not (old.submitted_by = public.me() or public.is_owner()) then raise exception 'Only the person who uploaded it can withdraw it'; end if;
  elsif new.status in ('applied', 'partly_applied', 'rejected') then
    if not public.is_approver() then raise exception 'Only the approver can review uploads'; end if;
    new.reviewed_by := public.me(); new.reviewed_at := now();
  else
    raise exception 'Only the approver can review uploads';
  end if;
  new.template := old.template; new.submitted_by := old.submitted_by; new.submitted_at := old.submitted_at; new.change_count := old.change_count;
  insert into activity (actor, action, detail) values (public.me(), 'upload_' || new.status, old.template || '|' || old.submitted_by);
  return new;
end $$;
drop trigger if exists uploads_guard on public.uploads;
create trigger uploads_guard before insert or update on public.uploads
  for each row execute function public.uploads_guard();

alter table public.uploads enable row level security;
drop policy if exists uploads_read on public.uploads;
create policy uploads_read on public.uploads for select to authenticated using (public.is_member());
drop policy if exists uploads_insert on public.uploads;
create policy uploads_insert on public.uploads for insert to authenticated with check (public.is_member());
drop policy if exists uploads_update on public.uploads;
create policy uploads_update on public.uploads for update to authenticated using (public.is_member()) with check (public.is_member());

-- ---------------------------------------------------------------------------
-- Row level security: members only, for everything
-- ---------------------------------------------------------------------------
alter table public.settings  enable row level security;
alter table public.members   enable row level security;
alter table public.items     enable row level security;
alter table public.activity  enable row level security;
alter table public.comments  enable row level security;
alter table public.documents enable row level security;
alter table public.doc_links enable row level security;
alter table public.issues    enable row level security;
alter table public.key_dates enable row level security;

do $$
declare t text;
begin
  foreach t in array array['settings','members','items','activity','comments','documents','doc_links','issues','key_dates'] loop
    execute format('drop policy if exists %I on public.%I', t || '_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_member())', t || '_read', t);
  end loop;
end $$;

drop policy if exists settings_write on public.settings;
create policy settings_write on public.settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin() and key <> 'allowed_domains');

drop policy if exists members_write on public.members;
create policy members_write on public.members for all to authenticated
  using (public.is_member()) with check (public.is_member());

drop policy if exists items_update on public.items;
create policy items_update on public.items for update to authenticated
  using (public.is_member()) with check (public.is_member());
drop policy if exists items_insert on public.items;
create policy items_insert on public.items for insert to authenticated with check (public.is_admin());
drop policy if exists items_delete on public.items;
create policy items_delete on public.items for delete to authenticated using (public.is_admin());

drop policy if exists comments_insert on public.comments;
create policy comments_insert on public.comments for insert to authenticated with check (public.is_member());
drop policy if exists comments_delete on public.comments;
create policy comments_delete on public.comments for delete to authenticated
  using (public.is_member() and (author = public.me() or public.is_admin()));

drop policy if exists documents_insert on public.documents;
create policy documents_insert on public.documents for insert to authenticated with check (public.is_member());
drop policy if exists documents_update on public.documents;
create policy documents_update on public.documents for update to authenticated
  using (public.is_member()) with check (public.is_member());
drop policy if exists documents_delete on public.documents;
create policy documents_delete on public.documents for delete to authenticated
  using (public.is_member() and (uploaded_by = public.me() or public.is_admin()));

drop policy if exists doc_links_write on public.doc_links;
create policy doc_links_write on public.doc_links for all to authenticated
  using (public.is_member()) with check (public.is_member());

drop policy if exists issues_write on public.issues;
create policy issues_write on public.issues for all to authenticated
  using (public.is_member()) with check (public.is_member());

drop policy if exists key_dates_write on public.key_dates;
create policy key_dates_write on public.key_dates for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Nobody signed out sees or changes anything.
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke insert, update, delete on public.activity from authenticated;
revoke insert, update, delete on public.grid_rows from authenticated;
revoke delete on public.uploads from authenticated;
grant execute on function public.set_grid_value(bigint, text, text) to authenticated;
grant execute on function public.copy_estimate() to authenticated;
grant execute on function public.set_grid_values(jsonb) to authenticated;
grant execute on function public.touch_me() to authenticated;

-- ---------------------------------------------------------------------------
-- File storage: private bucket, members only, 50 MB a file
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit)
values ('rfp-docs', 'rfp-docs', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = 52428800;

drop policy if exists rfp_docs_read on storage.objects;
create policy rfp_docs_read on storage.objects for select to authenticated
  using (bucket_id = 'rfp-docs' and public.is_member());
drop policy if exists rfp_docs_insert on storage.objects;
create policy rfp_docs_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'rfp-docs' and public.is_member());
drop policy if exists rfp_docs_delete on storage.objects;
create policy rfp_docs_delete on storage.objects for delete to authenticated
  using (bucket_id = 'rfp-docs' and public.is_member());

-- ---------------------------------------------------------------------------
-- Live updates for everyone with the hub open
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['items','comments','activity','documents','doc_links','issues','members','grid_rows','uploads'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
