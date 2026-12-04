-- =====================================================================
-- CONNECT Phase 6: Elections, results, disputes, representatives
-- Run AFTER Phases 1 to 5.
-- SECRET BALLOT: connect_ballots has NO user id and NO timestamp.
-- connect_vote_receipts says WHO voted (never for whom). They are only ever
-- written together, inside one function, and can never be changed or deleted.
-- =====================================================================

create or replace function public.connect_norm_matric(s text)
returns text language sql immutable as $$
  select upper(regexp_replace(coalesce(s, ''), '\s+', '', 'g'))
$$;

create or replace function public.connect_is_super()
returns boolean language sql stable security definer set search_path = public as $$
  select public.connect_has_role(auth.uid(), 'super_admin')
$$;

-- ---------- committees ----------
create table public.connect_committees (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(trim(name)) between 3 and 120),
  level text not null check (level in ('course','department','faculty','association','sug')),
  scope_label text,
  is_active boolean not null default true,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
create table public.connect_committee_members (
  committee_id uuid not null references public.connect_committees (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('chair','member')),
  added_by uuid references auth.users (id),
  added_at timestamptz not null default now(),
  primary key (committee_id, user_id)
);

-- ---------- elections ----------
create table public.connect_elections (
  id uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.connect_committees (id),
  title text not null check (char_length(trim(title)) between 3 and 150),
  level text not null check (level in ('course','department','faculty','association','sug')),
  scope_label text,
  description text,
  status text not null default 'draft'
    check (status in ('draft','announced','voting','closed','provisional','final','cancelled')),
  applications_close_at timestamptz not null,
  voting_opens_at timestamptz not null,
  voting_closes_at timestamptz not null,
  results_published_at timestamptz,
  dispute_ends_at timestamptz,
  finalized_at timestamptz,
  results_version int not null default 0,
  results_hash text,
  eligible_count int,
  turnout int,
  valid_votes int,
  abstentions int,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now(),
  check (applications_close_at < voting_opens_at and voting_opens_at < voting_closes_at)
);
create index connect_elections_status_idx on public.connect_elections (status);

create table public.connect_positions (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  title text not null check (char_length(trim(title)) between 2 and 100),
  sort int not null default 0,
  unique (election_id, title)
);

create table public.connect_candidates (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  position_id uuid not null references public.connect_positions (id),
  applicant_id uuid not null references auth.users (id),
  full_name text not null,
  matric_no text not null,
  department text,
  faculty text,
  photo_path text not null,
  manifesto text not null check (char_length(manifesto) between 20 and 3000),
  eligibility_info text,
  status text not null default 'pending' check (status in ('pending','approved','rejected','withdrawn')),
  review_note text,
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (election_id, position_id, applicant_id)
);
create index connect_candidates_election_idx on public.connect_candidates (election_id, status);

-- one voter register PER ELECTION (official list of matriculation numbers)
create table public.connect_voter_register (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  matric_norm text not null,
  matric_display text not null,
  full_name text,
  source text not null default 'upload' check (source in ('upload','manual')),
  status text not null default 'active' check (status in ('active','revoked')),
  added_by uuid references auth.users (id),
  added_at timestamptz not null default now(),
  unique (election_id, matric_norm)
);

-- WHO voted (no candidate, no timestamp). user_id has no foreign key on purpose.
create table public.connect_vote_receipts (
  election_id uuid not null references public.connect_elections (id),
  position_id uuid not null references public.connect_positions (id),
  user_id uuid not null,
  primary key (election_id, position_id, user_id)
);
-- WHAT was chosen (no user, no timestamp). NULL candidate = abstain.
create table public.connect_ballots (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  position_id uuid not null references public.connect_positions (id),
  candidate_id uuid references public.connect_candidates (id)
);
create index connect_ballots_tally_idx on public.connect_ballots (election_id, position_id, candidate_id);

create table public.connect_results (
  id bigserial primary key,
  election_id uuid not null references public.connect_elections (id),
  version int not null,
  position_id uuid not null references public.connect_positions (id),
  candidate_id uuid references public.connect_candidates (id),
  votes int not null,
  is_winner boolean not null default false,
  is_tie boolean not null default false
);
create index connect_results_idx on public.connect_results (election_id, version);

-- tamper-evident audit trail (each row hashes the previous one)
create table public.connect_election_audit (
  id bigserial primary key,
  election_id uuid not null references public.connect_elections (id),
  actor_id uuid,
  action text not null,
  details jsonb,
  created_at timestamptz not null,
  prev_hash text,
  hash text not null
);
create index connect_audit_idx on public.connect_election_audit (election_id, id);

create table public.connect_complaints (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  complainant_id uuid not null references auth.users (id),
  subject text not null check (char_length(trim(subject)) between 5 and 150),
  description text not null check (char_length(trim(description)) between 10 and 3000),
  evidence_path text,
  status text not null default 'open' check (status in ('open','investigating','upheld','rejected','resolved')),
  resolution_note text,
  handled_by uuid references auth.users (id),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create index connect_complaints_idx on public.connect_complaints (election_id, status);

create table public.connect_representatives (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.connect_elections (id),
  position_id uuid not null references public.connect_positions (id),
  user_id uuid not null references auth.users (id),
  full_name text not null,
  position_title text not null,
  level text not null,
  scope_label text,
  photo_path text,
  manifesto text,
  term_start timestamptz not null default now(),
  is_active boolean not null default true,
  unique (election_id, position_id)
);
create table public.connect_rep_updates (
  id uuid primary key default gen_random_uuid(),
  rep_id uuid not null references public.connect_representatives (id) on delete cascade,
  author_id uuid not null references auth.users (id),
  body text not null check (char_length(trim(body)) between 5 and 1000),
  status text not null default 'visible' check (status in ('visible','removed')),
  created_at timestamptz not null default now()
);

-- ---------- permanence: ballots, receipts, results and audit can never change ----------
create or replace function public.connect_block_mutation()
returns trigger language plpgsql as $$
begin
  raise exception 'This election record is permanent and cannot be changed or deleted';
end $$;
create trigger connect_ballots_immutable before update or delete on public.connect_ballots
  for each row execute function public.connect_block_mutation();
create trigger connect_ballots_no_truncate before truncate on public.connect_ballots
  for each statement execute function public.connect_block_mutation();
create trigger connect_receipts_immutable before update or delete on public.connect_vote_receipts
  for each row execute function public.connect_block_mutation();
create trigger connect_receipts_no_truncate before truncate on public.connect_vote_receipts
  for each statement execute function public.connect_block_mutation();
create trigger connect_results_immutable before update or delete on public.connect_results
  for each row execute function public.connect_block_mutation();
create trigger connect_audit_immutable before update or delete on public.connect_election_audit
  for each row execute function public.connect_block_mutation();
create trigger connect_audit_no_truncate before truncate on public.connect_election_audit
  for each statement execute function public.connect_block_mutation();

-- ---------- lock every table (RPC functions only) ----------
alter table public.connect_committees        enable row level security;
alter table public.connect_committee_members enable row level security;
alter table public.connect_elections         enable row level security;
alter table public.connect_positions         enable row level security;
alter table public.connect_candidates        enable row level security;
alter table public.connect_voter_register    enable row level security;
alter table public.connect_vote_receipts     enable row level security;
alter table public.connect_ballots           enable row level security;
alter table public.connect_results           enable row level security;
alter table public.connect_election_audit    enable row level security;
alter table public.connect_complaints        enable row level security;
alter table public.connect_representatives   enable row level security;
alter table public.connect_rep_updates       enable row level security;
revoke all on public.connect_committees, public.connect_committee_members, public.connect_elections,
  public.connect_positions, public.connect_candidates, public.connect_voter_register,
  public.connect_vote_receipts, public.connect_ballots, public.connect_results,
  public.connect_election_audit, public.connect_complaints, public.connect_representatives,
  public.connect_rep_updates from anon, authenticated;

-- ---------- helpers ----------
create or replace function public.connect_is_committee_member(_c uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_committee_members where committee_id = _c and user_id = auth.uid())
$$;
create or replace function public.connect_is_committee_chair(_c uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_committee_members
                 where committee_id = _c and user_id = auth.uid() and role = 'chair')
$$;
create or replace function public.connect_can_manage(_e uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_elections e
                 join public.connect_committee_members m on m.committee_id = e.committee_id and m.user_id = auth.uid()
                 where e.id = _e)
$$;
create or replace function public.connect_is_chair_of(_e uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_elections e
                 join public.connect_committee_members m on m.committee_id = e.committee_id
                      and m.user_id = auth.uid() and m.role = 'chair'
                 where e.id = _e)
$$;
create or replace function public.connect_can_monitor(_e uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.connect_can_manage(_e) or public.connect_is_admin()
$$;
create or replace function public.connect_is_eligible(_e uuid, _u uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.connect_profiles pr
    join public.connect_voter_register r on r.election_id = _e and r.status = 'active'
         and r.matric_norm = public.connect_norm_matric(pr.matric_no)
    where pr.id = _u and pr.account_status = 'active')
$$;
create or replace function public.connect_has_register_entry(_e uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.connect_profiles pr
    join public.connect_voter_register r on r.election_id = _e
         and r.matric_norm = public.connect_norm_matric(pr.matric_no)
    where pr.id = auth.uid())
$$;
create or replace function public.connect_election_visible(_e uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_elections where id = _e and status <> 'draft'
                 and (status in ('provisional','final') or public.connect_has_register_entry(_e)))
      or public.connect_can_monitor(_e)
$$;

create or replace function public.connect_audit(p_election uuid, p_action text, p_details jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare prev text; ts timestamptz := clock_timestamp(); h text;
begin
  perform pg_advisory_xact_lock(hashtext(p_election::text));
  select hash into prev from public.connect_election_audit where election_id = p_election order by id desc limit 1;
  h := encode(sha256(convert_to(
         coalesce(prev, '') || '|' || p_election::text || '|' || coalesce(auth.uid()::text, '') || '|' ||
         p_action || '|' || coalesce(p_details::text, '') || '|' ||
         to_char(ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US'), 'UTF8')), 'hex');
  insert into public.connect_election_audit (election_id, actor_id, action, details, created_at, prev_hash, hash)
  values (p_election, auth.uid(), p_action, p_details, ts, prev, h);
end $$;

create or replace function public.connect_notify_register(_e uuid, _title text, _body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select pr.id, 'election', _title, _body, '/explore/elections/e/' || _e::text
  from public.connect_voter_register r
  join public.connect_profiles pr on public.connect_norm_matric(pr.matric_no) = r.matric_norm
  where r.election_id = _e and r.status = 'active';
end $$;

-- ======================= committees (super admin) =======================
create or replace function public.connect_committee_save(p_id uuid, p_name text, p_level text, p_scope_label text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_super() then raise exception 'Only a Super Admin can manage electoral committees'; end if;
  if p_level not in ('course','department','faculty','association','sug') then raise exception 'Invalid level'; end if;
  if p_id is null then
    insert into public.connect_committees (name, level, scope_label, created_by)
    values (trim(p_name), p_level, nullif(trim(p_scope_label), ''), auth.uid()) returning id into new_id;
  else
    update public.connect_committees set name = trim(p_name), scope_label = nullif(trim(p_scope_label), '')
     where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Committee not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_committees_list()
returns table (committee_id uuid, name text, level text, scope_label text, is_active boolean,
               member_count bigint, my_role text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select c.id, c.name, c.level, c.scope_label, c.is_active,
         (select count(*) from public.connect_committee_members m where m.committee_id = c.id),
         (select m.role from public.connect_committee_members m where m.committee_id = c.id and m.user_id = auth.uid())
  from public.connect_committees c
  where public.connect_is_admin() or public.connect_is_committee_member(c.id)
  order by c.name;
end $$;

create or replace function public.connect_committee_members(p_committee uuid)
returns table (user_id uuid, full_name text, role text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not (public.connect_is_admin() or public.connect_is_committee_member(p_committee)) then
    raise exception 'Not allowed';
  end if;
  return query
  select m.user_id, pr.full_name, m.role
  from public.connect_committee_members m join public.connect_profiles pr on pr.id = m.user_id
  where m.committee_id = p_committee order by m.role, pr.full_name;
end $$;

create or replace function public.connect_committee_set_member(p_committee uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_super() then raise exception 'Only a Super Admin can assign committee members'; end if;
  if p_role is null then
    delete from public.connect_committee_members where committee_id = p_committee and user_id = p_user;
    return;
  end if;
  if p_role not in ('chair','member') then raise exception 'Invalid role'; end if;
  if not exists (select 1 from public.connect_profiles where id = p_user and account_status = 'active') then
    raise exception 'Student not found';
  end if;
  insert into public.connect_committee_members (committee_id, user_id, role, added_by)
  values (p_committee, p_user, p_role, auth.uid())
  on conflict (committee_id, user_id) do update set role = excluded.role;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (p_user, 'election', 'You were added to an electoral committee',
          'Open Explore, Elections to manage your elections.', '/explore/elections');
end $$;

create or replace function public.connect_my_committees()
returns table (committee_id uuid, name text, level text, scope_label text, my_role text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select c.id, c.name, c.level, c.scope_label, m.role
  from public.connect_committees c
  join public.connect_committee_members m on m.committee_id = c.id and m.user_id = auth.uid()
  where c.is_active order by c.name;
end $$;

-- ======================= elections =======================
create or replace function public.connect_elections_list(p_id uuid default null)
returns table (id uuid, committee_id uuid, title text, level text, scope_label text, description text,
               status text, applications_close_at timestamptz, voting_opens_at timestamptz,
               voting_closes_at timestamptz, results_published_at timestamptz, dispute_ends_at timestamptz,
               finalized_at timestamptz, eligible_count int, turnout int, valid_votes int, abstentions int,
               i_am_eligible boolean, i_have_voted boolean, can_manage boolean, is_chair boolean, can_monitor boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select e.id, e.committee_id, e.title, e.level, e.scope_label, e.description, e.status,
         e.applications_close_at, e.voting_opens_at, e.voting_closes_at, e.results_published_at,
         e.dispute_ends_at, e.finalized_at,
         case when e.status in ('provisional','final') then e.eligible_count end,
         case when e.status in ('provisional','final') then e.turnout end,
         case when e.status in ('provisional','final') then e.valid_votes end,
         case when e.status in ('provisional','final') then e.abstentions end,
         public.connect_is_eligible(e.id),
         exists (select 1 from public.connect_vote_receipts v where v.election_id = e.id and v.user_id = auth.uid()),
         public.connect_can_manage(e.id), public.connect_is_chair_of(e.id), public.connect_can_monitor(e.id)
  from public.connect_elections e
  where (p_id is null or e.id = p_id) and public.connect_election_visible(e.id)
  order by e.voting_opens_at desc
  limit 100;
end $$;

create or replace function public.connect_election_positions(p_election uuid)
returns table (id uuid, title text, sort int)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_election_visible(p_election) then raise exception 'Election not available'; end if;
  return query select p.id, p.title, p.sort from public.connect_positions p
               where p.election_id = p_election order by p.sort, p.title;
end $$;

create or replace function public.connect_election_save(
  p_id uuid, p_committee uuid, p_title text, p_scope_label text, p_description text,
  p_apps_close timestamptz, p_vote_open timestamptz, p_vote_close timestamptz)
returns uuid language plpgsql security definer set search_path = public as $$
declare c public.connect_committees%rowtype; st text; new_id uuid;
begin
  if not public.connect_is_committee_member(p_committee) then
    raise exception 'Only members of this electoral committee can do that';
  end if;
  select * into c from public.connect_committees where id = p_committee and is_active;
  if not found then raise exception 'Committee not found'; end if;
  if p_apps_close is null or p_vote_open is null or p_vote_close is null then raise exception 'Set all three dates'; end if;
  if not (p_apps_close < p_vote_open and p_vote_open < p_vote_close) then
    raise exception 'Order the dates: applications close, voting opens, voting closes';
  end if;
  if p_id is null then
    insert into public.connect_elections (committee_id, title, level, scope_label, description,
                                          applications_close_at, voting_opens_at, voting_closes_at, created_by)
    values (p_committee, trim(p_title), c.level, nullif(trim(p_scope_label), ''), nullif(trim(p_description), ''),
            p_apps_close, p_vote_open, p_vote_close, auth.uid())
    returning id into new_id;
    perform public.connect_audit(new_id, 'election_created', jsonb_build_object('title', trim(p_title), 'level', c.level));
  else
    select status into st from public.connect_elections where id = p_id and committee_id = p_committee;
    if st is null then raise exception 'Election not found'; end if;
    if st not in ('draft','announced') then raise exception 'This election can no longer be edited'; end if;
    update public.connect_elections
       set title = trim(p_title), scope_label = nullif(trim(p_scope_label), ''),
           description = nullif(trim(p_description), ''), applications_close_at = p_apps_close,
           voting_opens_at = p_vote_open, voting_closes_at = p_vote_close
     where id = p_id returning id into new_id;
    perform public.connect_audit(new_id, 'election_edited', jsonb_build_object('title', trim(p_title)));
  end if;
  return new_id;
end $$;

create or replace function public.connect_position_add(p_election uuid, p_title text)
returns void language plpgsql security definer set search_path = public as $$
declare st text;
begin
  if not public.connect_can_manage(p_election) then raise exception 'Not allowed'; end if;
  select status into st from public.connect_elections where id = p_election;
  if st <> 'draft' then raise exception 'Positions can only be added while the election is a draft'; end if;
  insert into public.connect_positions (election_id, title, sort)
  values (p_election, trim(p_title), (select coalesce(max(sort), 0) + 1 from public.connect_positions where election_id = p_election));
  perform public.connect_audit(p_election, 'position_added', jsonb_build_object('title', trim(p_title)));
end $$;

create or replace function public.connect_position_remove(p_position uuid)
returns void language plpgsql security definer set search_path = public as $$
declare e uuid; st text;
begin
  select election_id into e from public.connect_positions where id = p_position;
  if e is null or not public.connect_can_manage(e) then raise exception 'Not allowed'; end if;
  select status into st from public.connect_elections where id = e;
  if st <> 'draft' then raise exception 'Positions can only be removed while the election is a draft'; end if;
  if exists (select 1 from public.connect_candidates where position_id = p_position) then
    raise exception 'This position already has candidates';
  end if;
  delete from public.connect_positions where id = p_position;
  perform public.connect_audit(e, 'position_removed', '{}'::jsonb);
end $$;

create or replace function public.connect_election_action(p_election uuid, p_action text)
returns void language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; n int;
begin
  if not public.connect_can_manage(p_election) then raise exception 'Only the electoral committee can do that'; end if;
  select * into e from public.connect_elections where id = p_election for update;
  if p_action = 'announce' then
    if e.status <> 'draft' then raise exception 'Only a draft election can be announced'; end if;
    if not exists (select 1 from public.connect_positions where election_id = p_election) then
      raise exception 'Add at least one position first';
    end if;
    select count(*) into n from public.connect_voter_register where election_id = p_election and status = 'active';
    if n = 0 then raise exception 'Upload the voter register first'; end if;
    update public.connect_elections set status = 'announced' where id = p_election;
    perform public.connect_audit(p_election, 'announced', jsonb_build_object('register_size', n));
    perform public.connect_notify_register(p_election, 'Election announced: ' || e.title,
            'Applications for candidates are open. Open the election to apply.');
  elsif p_action = 'open_voting' then
    if e.status <> 'announced' then raise exception 'Voting can only open after the election is announced'; end if;
    if now() < e.voting_opens_at then raise exception 'It is not yet the scheduled voting start time'; end if;
    if exists (select 1 from public.connect_candidates where election_id = p_election and status = 'pending') then
      raise exception 'Review all pending candidate applications first';
    end if;
    if exists (select 1 from public.connect_positions p where p.election_id = p_election
               and not exists (select 1 from public.connect_candidates c
                               where c.position_id = p.id and c.status = 'approved')) then
      raise exception 'Every position needs at least one approved candidate';
    end if;
    update public.connect_elections set status = 'voting' where id = p_election;
    perform public.connect_audit(p_election, 'voting_opened', '{}'::jsonb);
    perform public.connect_notify_register(p_election, 'Voting is open: ' || e.title, 'Cast your vote now.');
  elsif p_action = 'close_voting' then
    if e.status <> 'voting' then raise exception 'Voting is not open'; end if;
    update public.connect_elections set status = 'closed' where id = p_election;
    perform public.connect_audit(p_election, 'voting_closed',
      jsonb_build_object('voters', (select count(distinct user_id) from public.connect_vote_receipts where election_id = p_election)));
  elsif p_action = 'cancel' then
    if not public.connect_is_chair_of(p_election) then raise exception 'Only the chair can cancel an election'; end if;
    if e.status not in ('draft','announced') then raise exception 'It is too late to cancel this election'; end if;
    update public.connect_elections set status = 'cancelled' where id = p_election;
    perform public.connect_audit(p_election, 'cancelled', '{}'::jsonb);
  else
    raise exception 'Unknown action';
  end if;
end $$;

create or replace function public.connect_election_stats(p_election uuid)
returns table (eligible_count bigint, voters_count bigint, pending_candidates bigint,
               approved_candidates bigint, open_complaints bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_can_monitor(p_election) then raise exception 'Not allowed'; end if;
  return query select
    (select count(*) from public.connect_voter_register where election_id = p_election and status = 'active'),
    (select count(distinct user_id) from public.connect_vote_receipts where election_id = p_election),
    (select count(*) from public.connect_candidates where election_id = p_election and status = 'pending'),
    (select count(*) from public.connect_candidates where election_id = p_election and status = 'approved'),
    (select count(*) from public.connect_complaints where election_id = p_election and status in ('open','investigating'));
end $$;

-- ======================= voter register =======================
create or replace function public.connect_register_add(
  p_election uuid, p_matrics text[], p_names text[] default null, p_source text default 'upload')
returns int language plpgsql security definer set search_path = public as $$
declare n int := 0; i int; m text; nm text; st text;
begin
  if not public.connect_can_manage(p_election) then raise exception 'Only the electoral committee can edit the register'; end if;
  select status into st from public.connect_elections where id = p_election;
  if st not in ('draft','announced','voting') then raise exception 'The voter register is closed for this election'; end if;
  if p_source not in ('upload','manual') then raise exception 'Invalid source'; end if;
  if coalesce(array_length(p_matrics, 1), 0) = 0 then raise exception 'No matriculation numbers provided'; end if;
  if array_length(p_matrics, 1) > 5000 then raise exception 'Add at most 5000 numbers at a time'; end if;
  for i in 1..array_length(p_matrics, 1) loop
    m := trim(p_matrics[i]);
    continue when m is null or m = '' or char_length(m) > 40;
    nm := case when p_names is not null and i <= coalesce(array_length(p_names, 1), 0)
               then nullif(trim(p_names[i]), '') else null end;
    insert into public.connect_voter_register (election_id, matric_norm, matric_display, full_name, source, added_by)
    values (p_election, public.connect_norm_matric(m), upper(m), nm, p_source, auth.uid())
    on conflict (election_id, matric_norm) do nothing;
    if found then n := n + 1; end if;
  end loop;
  perform public.connect_audit(p_election, 'register_added', jsonb_build_object('added', n, 'source', p_source));
  return n;
end $$;

create or replace function public.connect_register_list(p_election uuid)
returns table (id uuid, matric_display text, full_name text, source text, status text,
               account_name text, has_account boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not (public.connect_can_manage(p_election) or public.connect_is_super()) then raise exception 'Not allowed'; end if;
  return query
  select r.id, r.matric_display, r.full_name, r.source, r.status, pr.full_name, pr.id is not null
  from public.connect_voter_register r
  left join public.connect_profiles pr on public.connect_norm_matric(pr.matric_no) = r.matric_norm
  where r.election_id = p_election order by r.matric_display limit 3000;
end $$;

create or replace function public.connect_register_revoke(p_register uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare e uuid; st text; mat text;
begin
  select election_id, matric_display into e, mat from public.connect_voter_register where id = p_register;
  if e is null or not public.connect_can_manage(e) then raise exception 'Not allowed'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 5 then raise exception 'Give a reason'; end if;
  select status into st from public.connect_elections where id = e;
  if st not in ('draft','announced','voting') then raise exception 'The voter register is closed'; end if;
  update public.connect_voter_register set status = 'revoked' where id = p_register;
  perform public.connect_audit(e, 'voter_revoked', jsonb_build_object('matric', mat, 'reason', trim(p_reason)));
end $$;

-- ======================= candidates =======================
create or replace function public.connect_apply_candidate(
  p_election uuid, p_position uuid, p_manifesto text, p_eligibility text, p_photo_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; p public.connect_profiles%rowtype; dept text; fac text; new_id uuid;
begin
  select * into e from public.connect_elections where id = p_election;
  if not found or e.status <> 'announced' or now() > e.applications_close_at then
    raise exception 'Applications are not open for this election';
  end if;
  select * into p from public.connect_profiles where id = auth.uid() and account_status = 'active';
  if not found then raise exception 'Account not found'; end if;
  if not public.connect_is_eligible(p_election) then raise exception 'You are not on the voter register for this election'; end if;
  if not exists (select 1 from public.connect_positions where id = p_position and election_id = p_election) then
    raise exception 'Invalid position';
  end if;
  if p_photo_path is null or p_photo_path not like (auth.uid()::text || '/%') then raise exception 'A passport photograph is required'; end if;
  select coalesce(d.name, p.department_other), coalesce(f.name, p.faculty_other) into dept, fac
  from (select 1) x left join public.connect_departments d on d.id = p.department_id
                    left join public.connect_faculties f on f.id = p.faculty_id;
  begin
    insert into public.connect_candidates (election_id, position_id, applicant_id, full_name, matric_no,
                                           department, faculty, photo_path, manifesto, eligibility_info)
    values (p_election, p_position, auth.uid(), p.full_name, p.matric_no, dept, fac, p_photo_path,
            trim(p_manifesto), nullif(trim(p_eligibility), ''))
    returning id into new_id;
  exception when unique_violation then
    raise exception 'You have already applied for this position';
  end;
  perform public.connect_audit(p_election, 'candidate_applied', jsonb_build_object('candidate', new_id));
  return new_id;
end $$;

create or replace function public.connect_withdraw_candidacy(p_candidate uuid)
returns void language plpgsql security definer set search_path = public as $$
declare e uuid; st text;
begin
  select election_id into e from public.connect_candidates where id = p_candidate and applicant_id = auth.uid();
  if e is null then raise exception 'Application not found'; end if;
  select status into st from public.connect_elections where id = e;
  if st not in ('announced') then raise exception 'You can only withdraw before voting opens'; end if;
  update public.connect_candidates set status = 'withdrawn' where id = p_candidate;
  perform public.connect_audit(e, 'candidate_withdrew', jsonb_build_object('candidate', p_candidate));
end $$;

create or replace function public.connect_review_candidate(p_candidate uuid, p_approve boolean, p_note text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_candidates%rowtype; st text;
begin
  select * into c from public.connect_candidates where id = p_candidate;
  if not found or not public.connect_can_manage(c.election_id) then raise exception 'Not allowed'; end if;
  select status into st from public.connect_elections where id = c.election_id;
  if st not in ('announced') then raise exception 'Candidates can only be reviewed before voting opens'; end if;
  if not p_approve and char_length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Give a reason for rejecting'; end if;
  if p_approve and not public.connect_is_eligible(c.election_id, c.applicant_id) then
    raise exception 'This applicant is not on the active voter register';
  end if;
  update public.connect_candidates
     set status = case when p_approve then 'approved' else 'rejected' end,
         review_note = nullif(trim(p_note), ''), reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_candidate;
  perform public.connect_audit(c.election_id, case when p_approve then 'candidate_approved' else 'candidate_rejected' end,
                               jsonb_build_object('candidate', p_candidate));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (c.applicant_id, 'election',
          case when p_approve then 'Your candidacy was approved' else 'Your candidacy was not approved' end,
          nullif(trim(p_note), ''), '/explore/elections/e/' || c.election_id::text);
end $$;

create or replace function public.connect_election_candidates(p_election uuid)
returns table (id uuid, position_id uuid, applicant_id uuid, full_name text, matric_no text, department text,
               faculty text, photo_path text, manifesto text, eligibility_info text, status text,
               review_note text, is_mine boolean, in_register boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare mgr boolean := public.connect_can_manage(p_election);
begin
  if not public.connect_election_visible(p_election) then raise exception 'Election not available'; end if;
  return query
  select c.id, c.position_id, c.applicant_id, c.full_name,
         case when mgr or c.applicant_id = auth.uid() then c.matric_no end,
         c.department, c.faculty, c.photo_path, c.manifesto,
         case when mgr or c.applicant_id = auth.uid() then c.eligibility_info end,
         c.status,
         case when mgr or c.applicant_id = auth.uid() then c.review_note end,
         c.applicant_id = auth.uid(),
         case when mgr then public.connect_is_eligible(p_election, c.applicant_id) end
  from public.connect_candidates c
  where c.election_id = p_election
    and (c.status = 'approved' or c.applicant_id = auth.uid() or public.connect_can_monitor(p_election))
  order by c.full_name;
end $$;

-- ======================= VOTING (secret ballot) =======================
create or replace function public.connect_cast_vote(p_election uuid, p_choices jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; n_pos int; ch jsonb; pid uuid; cid uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select * into e from public.connect_elections where id = p_election;
  if not found or e.status <> 'voting' then raise exception 'Voting is not open'; end if;
  if now() < e.voting_opens_at or now() > e.voting_closes_at then raise exception 'Voting is outside the allowed time'; end if;
  if not public.connect_is_eligible(p_election) then raise exception 'You are not eligible to vote in this election'; end if;
  select count(*) into n_pos from public.connect_positions where election_id = p_election;
  if n_pos = 0 or jsonb_typeof(p_choices) <> 'array' or jsonb_array_length(p_choices) <> n_pos then
    raise exception 'Please make a choice for every position';
  end if;
  for ch in select * from jsonb_array_elements(p_choices) loop
    pid := (ch->>'position_id')::uuid;
    cid := nullif(ch->>'candidate_id', '')::uuid;
    if not exists (select 1 from public.connect_positions where id = pid and election_id = p_election) then
      raise exception 'Invalid position';
    end if;
    if cid is not null and not exists (select 1 from public.connect_candidates
         where id = cid and position_id = pid and election_id = p_election and status = 'approved') then
      raise exception 'Invalid candidate';
    end if;
    begin
      insert into public.connect_vote_receipts (election_id, position_id, user_id) values (p_election, pid, auth.uid());
    exception when unique_violation then
      raise exception 'You have already voted in this election';
    end;
    insert into public.connect_ballots (election_id, position_id, candidate_id) values (p_election, pid, cid);
  end loop;
end $$;

-- ======================= tally and results =======================
create or replace function public.connect_tally(p_election uuid)
returns table (position_id uuid, position_title text, candidate_id uuid, candidate_name text, votes bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not (public.connect_can_manage(p_election) or public.connect_is_super()) then raise exception 'Not allowed'; end if;
  if not exists (select 1 from public.connect_elections where id = p_election
                 and status in ('closed','provisional','final')) then
    raise exception 'The count is only available after voting has closed';
  end if;
  return query
  select p.id, p.title, c.id, coalesce(c.full_name, 'Abstained'),
         (select count(*) from public.connect_ballots b
          where b.election_id = p_election and b.position_id = p.id and b.candidate_id is not distinct from c.id)
  from public.connect_positions p
  cross join lateral (
    select cc.id, cc.full_name from public.connect_candidates cc
     where cc.position_id = p.id and cc.status = 'approved'
    union all select null::uuid, null::text) c
  where p.election_id = p_election
  order by p.sort, p.title, 5 desc;
end $$;

create or replace function public.connect_publish_results(p_election uuid, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; v int; tie boolean; h text; elig int; turn int; valid int; abst int;
begin
  select * into e from public.connect_elections where id = p_election for update;
  if not found then raise exception 'Election not found'; end if;
  if not public.connect_is_chair_of(p_election) then
    raise exception 'Only the committee chair can approve publication of results';
  end if;
  if e.status <> 'closed' then raise exception 'Results can only be published after voting has closed'; end if;
  v := e.results_version + 1;

  with counts as (
    select b.position_id, b.candidate_id, count(*)::int as votes
      from public.connect_ballots b where b.election_id = p_election group by b.position_id, b.candidate_id
    union all
    select c.position_id, c.id, 0 from public.connect_candidates c
     where c.election_id = p_election and c.status = 'approved'
       and not exists (select 1 from public.connect_ballots b where b.candidate_id = c.id)
  ), ranked as (
    select position_id, candidate_id, votes,
           max(votes) filter (where candidate_id is not null) over (partition by position_id) as mx
    from counts
  ), flagged as (
    select *, (candidate_id is not null and votes = mx and votes > 0) as win,
           count(*) filter (where candidate_id is not null and votes = mx and votes > 0)
             over (partition by position_id) as winners
    from ranked
  )
  insert into public.connect_results (election_id, version, position_id, candidate_id, votes, is_winner, is_tie)
  select p_election, v, position_id, candidate_id, votes, win, (win and winners > 1) from flagged;

  select exists (select 1 from public.connect_results where election_id = p_election and version = v and is_tie) into tie;
  if tie and char_length(trim(coalesce(p_note, ''))) < 5 then
    raise exception 'There is a tie. Add a note acknowledging it before publishing';
  end if;

  select count(*) into elig from public.connect_voter_register where election_id = p_election and status = 'active';
  select count(distinct user_id) into turn from public.connect_vote_receipts where election_id = p_election;
  select count(*) into valid from public.connect_ballots where election_id = p_election and candidate_id is not null;
  select count(*) into abst from public.connect_ballots where election_id = p_election and candidate_id is null;
  select encode(sha256(convert_to(string_agg(position_id::text || ':' || coalesce(candidate_id::text, 'abstain') || ':' || votes::text,
                ',' order by position_id::text, candidate_id::text), 'UTF8')), 'hex')
    into h from public.connect_results where election_id = p_election and version = v;

  update public.connect_elections
     set status = 'provisional', results_version = v, results_hash = h, results_published_at = now(),
         dispute_ends_at = now() + interval '48 hours', eligible_count = elig, turnout = turn,
         valid_votes = valid, abstentions = abst
   where id = p_election;
  perform public.connect_audit(p_election, 'results_published_provisional',
    jsonb_build_object('version', v, 'hash', h, 'turnout', turn, 'valid_votes', valid, 'abstentions', abst,
                       'tie', tie, 'note', nullif(trim(p_note), '')));
  perform public.connect_notify_register(p_election, 'Provisional results: ' || e.title,
          'Results are published. You have 48 hours to submit complaints.');
end $$;

create or replace function public.connect_withdraw_results(p_election uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_chair_of(p_election) then raise exception 'Only the committee chair can do that'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 10 then raise exception 'Give a clear reason (at least 10 characters)'; end if;
  if not exists (select 1 from public.connect_elections where id = p_election and status = 'provisional') then
    raise exception 'Only provisional results can be withdrawn';
  end if;
  update public.connect_elections
     set status = 'closed', results_published_at = null, dispute_ends_at = null
   where id = p_election;
  perform public.connect_audit(p_election, 'results_withdrawn', jsonb_build_object('reason', trim(p_reason)));
end $$;

create or replace function public.connect_recount(p_election uuid, p_reason text)
returns boolean language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; same boolean := true; cur text;
begin
  if not public.connect_can_manage(p_election) then raise exception 'Not allowed'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 5 then raise exception 'Give a reason for the recount'; end if;
  select * into e from public.connect_elections where id = p_election;
  if e.status not in ('closed','provisional') then raise exception 'A recount needs closed or provisional results'; end if;
  if e.results_hash is not null then
    select encode(sha256(convert_to(string_agg(position_id::text || ':' || coalesce(candidate_id::text, 'abstain') || ':' || votes::text,
                  ',' order by position_id::text, candidate_id::text), 'UTF8')), 'hex')
      into cur
    from (select b.position_id, b.candidate_id, count(*)::int as votes
            from public.connect_ballots b where b.election_id = p_election group by 1, 2
          union all
          select c.position_id, c.id, 0 from public.connect_candidates c
           where c.election_id = p_election and c.status = 'approved'
             and not exists (select 1 from public.connect_ballots b where b.candidate_id = c.id)) t;
    same := (cur = e.results_hash);
  end if;
  perform public.connect_audit(p_election, 'recount', jsonb_build_object('reason', trim(p_reason), 'matches_published', same));
  return same;
end $$;

create or replace function public.connect_finalize_results(p_election uuid)
returns void language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype;
begin
  select * into e from public.connect_elections where id = p_election for update;
  if not found then raise exception 'Election not found'; end if;
  if not public.connect_is_chair_of(p_election) then raise exception 'Only the committee chair can finalize results'; end if;
  if e.status <> 'provisional' then raise exception 'Only provisional results can be finalized'; end if;
  if now() < e.dispute_ends_at then raise exception 'The 48-hour dispute period has not ended yet'; end if;
  if exists (select 1 from public.connect_complaints where election_id = p_election and status in ('open','investigating')) then
    raise exception 'Resolve all outstanding complaints first';
  end if;
  update public.connect_elections set status = 'final', finalized_at = now() where id = p_election;
  insert into public.connect_representatives (election_id, position_id, user_id, full_name, position_title,
                                              level, scope_label, photo_path, manifesto)
  select p_election, r.position_id, c.applicant_id, c.full_name, p.title, e.level, e.scope_label, c.photo_path, c.manifesto
  from public.connect_results r
  join public.connect_candidates c on c.id = r.candidate_id
  join public.connect_positions p on p.id = r.position_id
  where r.election_id = p_election and r.version = e.results_version and r.is_winner and not r.is_tie
  on conflict (election_id, position_id) do nothing;
  perform public.connect_audit(p_election, 'results_finalized', jsonb_build_object('hash', e.results_hash));
  perform public.connect_notify_register(p_election, 'Final results: ' || e.title, 'The results are now final.');
end $$;

create or replace function public.connect_public_results(p_election uuid)
returns table (position_id uuid, position_title text, candidate_id uuid, candidate_name text,
               photo_path text, votes int, is_winner boolean, is_tie boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if not exists (select 1 from public.connect_elections where id = p_election and status in ('provisional','final')) then
    raise exception 'Results have not been published';
  end if;
  return query
  select r.position_id, p.title, r.candidate_id, coalesce(c.full_name, 'Abstained'), c.photo_path,
         r.votes, r.is_winner, r.is_tie
  from public.connect_results r
  join public.connect_elections e on e.id = r.election_id and r.version = e.results_version
  join public.connect_positions p on p.id = r.position_id
  left join public.connect_candidates c on c.id = r.candidate_id
  where r.election_id = p_election order by p.sort, p.title, r.votes desc;
end $$;

-- ======================= complaints =======================
create or replace function public.connect_complaint_submit(
  p_election uuid, p_subject text, p_description text, p_evidence_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare e public.connect_elections%rowtype; new_id uuid;
begin
  select * into e from public.connect_elections where id = p_election;
  if not found or not public.connect_election_visible(p_election) then raise exception 'Election not available'; end if;
  if e.status not in ('voting','closed','provisional') then raise exception 'Complaints are not open for this election'; end if;
  if e.status = 'provisional' and now() > e.dispute_ends_at then raise exception 'The 48-hour dispute period has ended'; end if;
  if (select count(*) from public.connect_complaints where election_id = p_election and complainant_id = auth.uid()) >= 3 then
    raise exception 'You have reached the limit of 3 complaints for this election';
  end if;
  if p_evidence_path is not null and p_evidence_path not like (auth.uid()::text || '/' || p_election::text || '/%') then
    raise exception 'Invalid evidence file';
  end if;
  insert into public.connect_complaints (election_id, complainant_id, subject, description, evidence_path)
  values (p_election, auth.uid(), trim(p_subject), trim(p_description), p_evidence_path)
  returning id into new_id;
  perform public.connect_audit(p_election, 'complaint_filed', jsonb_build_object('complaint', new_id));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select m.user_id, 'election', 'New election complaint', left(trim(p_subject), 120),
         '/explore/elections/committee/manage/' || p_election::text
  from public.connect_committee_members m where m.committee_id = e.committee_id;
  return new_id;
end $$;

create or replace function public.connect_my_complaints(p_election uuid)
returns table (id uuid, subject text, description text, status text, resolution_note text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  return query select c.id, c.subject, c.description, c.status, c.resolution_note, c.created_at
               from public.connect_complaints c
               where c.election_id = p_election and c.complainant_id = auth.uid() order by c.created_at desc;
end $$;

create or replace function public.connect_complaints_list(p_election uuid)
returns table (id uuid, complainant_name text, subject text, description text, evidence_path text,
               status text, resolution_note text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not (public.connect_can_manage(p_election) or public.connect_is_super()) then raise exception 'Not allowed'; end if;
  return query
  select c.id, pr.full_name, c.subject, c.description, c.evidence_path, c.status, c.resolution_note, c.created_at
  from public.connect_complaints c join public.connect_profiles pr on pr.id = c.complainant_id
  where c.election_id = p_election order by c.created_at desc;
end $$;

create or replace function public.connect_complaint_update(p_complaint uuid, p_status text, p_note text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_complaints%rowtype;
begin
  select * into c from public.connect_complaints where id = p_complaint;
  if not found or not public.connect_can_manage(c.election_id) then raise exception 'Not allowed'; end if;
  if p_status not in ('investigating','upheld','rejected','resolved') then raise exception 'Invalid status'; end if;
  if p_status in ('upheld','rejected','resolved') and char_length(trim(coalesce(p_note, ''))) < 5 then
    raise exception 'Add a resolution note';
  end if;
  update public.connect_complaints
     set status = p_status, resolution_note = nullif(trim(p_note), ''), handled_by = auth.uid(),
         resolved_at = case when p_status = 'investigating' then null else now() end
   where id = p_complaint;
  perform public.connect_audit(c.election_id, 'complaint_' || p_status, jsonb_build_object('complaint', p_complaint));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (c.complainant_id, 'election', 'Update on your complaint: ' || p_status, nullif(trim(p_note), ''),
          '/explore/elections/e/' || c.election_id::text);
end $$;

-- ======================= audit =======================
create or replace function public.connect_audit_list(p_election uuid)
returns table (id bigint, action text, details jsonb, created_at timestamptz, actor_name text, hash text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_can_monitor(p_election) then raise exception 'Not allowed'; end if;
  return query
  select a.id, a.action, a.details, a.created_at, pr.full_name, a.hash
  from public.connect_election_audit a left join public.connect_profiles pr on pr.id = a.actor_id
  where a.election_id = p_election order by a.id desc limit 300;
end $$;

create or replace function public.connect_verify_audit(p_election uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare r record; prev text := null; expect text;
begin
  if not public.connect_can_monitor(p_election) then raise exception 'Not allowed'; end if;
  for r in select * from public.connect_election_audit where election_id = p_election order by id loop
    if r.prev_hash is distinct from prev then return false; end if;
    expect := encode(sha256(convert_to(
      coalesce(prev, '') || '|' || r.election_id::text || '|' || coalesce(r.actor_id::text, '') || '|' ||
      r.action || '|' || coalesce(r.details::text, '') || '|' ||
      to_char(r.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US'), 'UTF8')), 'hex');
    if expect <> r.hash then return false; end if;
    prev := r.hash;
  end loop;
  return true;
end $$;

-- ======================= representatives and accountability =======================
create or replace function public.connect_reps_list(p_level text default null)
returns table (id uuid, user_id uuid, full_name text, position_title text, level text, scope_label text,
               photo_path text, manifesto text, term_start timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select r.id, r.user_id, r.full_name, r.position_title, r.level, r.scope_label, r.photo_path, r.manifesto, r.term_start
  from public.connect_representatives r
  where r.is_active and (p_level is null or r.level = p_level) order by r.level, r.full_name;
end $$;

create or replace function public.connect_rep_updates_list(p_rep uuid)
returns table (id uuid, body text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query select u.id, u.body, u.created_at from public.connect_rep_updates u
               where u.rep_id = p_rep and u.status = 'visible' order by u.created_at desc limit 50;
end $$;

create or replace function public.connect_rep_post_update(p_rep uuid, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_representatives where id = p_rep and user_id = auth.uid() and is_active) then
    raise exception 'Only the representative can post updates';
  end if;
  insert into public.connect_rep_updates (rep_id, author_id, body) values (p_rep, auth.uid(), trim(p_body));
end $$;

create or replace function public.connect_rep_update_remove(p_update uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (public.connect_is_moderator() or exists (select 1 from public.connect_rep_updates where id = p_update and author_id = auth.uid())) then
    raise exception 'Not allowed';
  end if;
  update public.connect_rep_updates set status = 'removed' where id = p_update;
end $$;

-- ======================= storage =======================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('connect-candidates', 'connect-candidates', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "connect candidates upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-candidates' and (storage.foldername(name))[1] = auth.uid()::text);

create or replace function public.connect_evidence_ok(_name text, _write boolean)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare u text := split_part(_name, '/', 1); e text := split_part(_name, '/', 2);
begin
  if u = auth.uid()::text then return true; end if;
  if _write or e !~ '^[0-9a-fA-F-]{36}$' then return false; end if;
  return public.connect_can_manage(e::uuid);
end $$;
insert into storage.buckets (id, name, public, file_size_limit)
values ('connect-evidence', 'connect-evidence', false, 5242880) on conflict (id) do nothing;
create policy "connect evidence upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-evidence' and public.connect_evidence_ok(name, true));
create policy "connect evidence read" on storage.objects for select to authenticated
  using (bucket_id = 'connect-evidence' and public.connect_evidence_ok(name, false));

-- ======================= who may call what =======================
revoke all on function public.connect_audit(uuid, text, jsonb) from public, anon, authenticated;
revoke all on function public.connect_notify_register(uuid, text, text) from public, anon, authenticated;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_committee_save','connect_committees_list','connect_committee_members',
      'connect_committee_set_member','connect_my_committees',
      'connect_elections_list','connect_election_positions','connect_election_save',
      'connect_position_add','connect_position_remove','connect_election_action','connect_election_stats',
      'connect_register_add','connect_register_list','connect_register_revoke',
      'connect_apply_candidate','connect_withdraw_candidacy','connect_review_candidate',
      'connect_election_candidates','connect_cast_vote','connect_tally','connect_publish_results',
      'connect_withdraw_results','connect_recount','connect_finalize_results','connect_public_results',
      'connect_complaint_submit','connect_my_complaints','connect_complaints_list','connect_complaint_update',
      'connect_audit_list','connect_verify_audit','connect_reps_list','connect_rep_updates_list',
      'connect_rep_post_update','connect_rep_update_remove')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
