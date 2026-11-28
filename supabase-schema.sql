-- Schema for offline-first assembly data synchronization.
-- Run or re-run this idempotent script in Supabase SQL Editor to apply schema and access updates.

create table if not exists public.assembly_memberships (
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'proclamateur' check (role in ('owner', 'coordinateur', 'secretaire', 'proclamateur', 'assistant', 'ancien', 'responsable_predication')),
  proclamateur_id text,
  created_at timestamptz not null default now(),
  primary key (assembly_id, user_id)
);

alter table public.assembly_memberships add column if not exists proclamateur_id text;

alter table public.assembly_memberships drop constraint if exists assembly_memberships_role_check;
alter table public.assembly_memberships drop constraint if exists assemblymemberships_role_check;
update public.assembly_memberships set role = 'coordinateur' where role = 'admin';
update public.assembly_memberships set role = 'proclamateur' where role = 'member';
alter table public.assembly_memberships add constraint assemblymemberships_role_check
  check (role in ('owner', 'coordinateur', 'secretaire', 'proclamateur', 'assistant', 'ancien', 'responsable_predication'));

create table if not exists public.app_sync_records (
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  database_name text not null,
  store_name text not null,
  record_id text not null,
  payload jsonb not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (assembly_id, database_name, store_name, record_id)
);

create table if not exists public.assembly_page_permissions (
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  page_key text not null,
  created_at timestamptz not null default now(),
  primary key (assembly_id, user_id, page_key)
);

create table if not exists public.assembly_access_requests (
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (assembly_id, user_id)
);

create table if not exists public.assembly_member_private_data (
  assembly_id text not null,
  proclamateur_id text not null,
  birthdate date,
  emergency_contact_name text,
  emergency_contact_phone text,
  updated_at timestamptz not null default now(),
  primary key (assembly_id, proclamateur_id)
);

create table if not exists public.assembly_emergency_contact_requests (
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (assembly_id, user_id)
);

create table if not exists public.assembly_action_requests (
  id bigint generated always as identity primary key,
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  action_key text not null check (action_key in ('rapports:saisie-tous', 'rapports:absents', 'rapports:rappels')),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  reviewer_message text,
  unique (assembly_id, user_id, action_key)
);

create table if not exists public.assembly_auth_deletion_queue (
  assembly_id text not null,
  user_id uuid not null,
  requested_at timestamptz not null default now(),
  last_error text,
  primary key (assembly_id, user_id)
);

revoke all on public.assembly_member_private_data, public.assembly_emergency_contact_requests from public, anon, authenticated;
alter table public.assembly_action_requests enable row level security;
revoke all on public.assembly_action_requests from public, anon, authenticated;
alter table public.assembly_auth_deletion_queue enable row level security;
revoke all on public.assembly_auth_deletion_queue from public, anon, authenticated;
grant all on public.assembly_auth_deletion_queue to service_role;

create table if not exists public.assembly_member_invitations (
  token text primary key,
  assembly_id text not null,
  proclamateur_id text not null,
  target_email text not null,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null
);

alter table public.assembly_member_invitations add column if not exists target_email text;

create table if not exists public.assembly_inbox_messages (
  id bigint generated always as identity primary key,
  assembly_id text not null,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  category text not null check (category in ('rapport_personnel', 'rapport_groupe', 'rapport_recu', 'rappel_rapport', 'suivi_pastoral')),
  title text not null,
  body text not null,
  reference_month text,
  dedupe_key text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  read_at timestamptz,
  unique (assembly_id, recipient_user_id, dedupe_key)
);

create table if not exists public.assembly_whatsapp_consents (
  assembly_id text not null,
  proclamateur_id text not null,
  consented boolean not null default false,
  consented_phone text,
  consented_at timestamptz,
  revoked_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (assembly_id, proclamateur_id)
);

alter table public.assembly_whatsapp_consents
  add column if not exists consented_phone text;

create table if not exists public.assembly_whatsapp_deliveries (
  assembly_id text not null,
  proclamateur_id text not null,
  report_month text not null check (report_month ~ '^[0-9]{4}-[0-9]{2}$'),
  reminder_kind text not null default 'secretary'
    check (reminder_kind in ('before-month-end', 'after-month-5', 'after-month-10', 'secretary', 'secretary-follow-up', 'manager')),
  status text not null check (status in ('queued', 'sent', 'failed')),
  provider_message_id text,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (assembly_id, proclamateur_id, report_month)
);

create table if not exists public.assembly_report_reminder_actions (
  assembly_id text not null,
  report_month text not null check (report_month ~ '^[0-9]{4}-[0-9]{2}$'),
  group_key text not null,
  triggered_by uuid not null references auth.users(id) on delete cascade,
  triggered_at timestamptz not null default now(),
  primary key (assembly_id, report_month, group_key)
);

create table if not exists public.assembly_report_manual_reminders (
  assembly_id text not null,
  proclamateur_id text not null,
  report_month text not null check (report_month ~ '^[0-9]{4}-[0-9]{2}$'),
  sent_by uuid not null references auth.users(id) on delete cascade,
  sent_at timestamptz not null default now(),
  primary key (assembly_id, proclamateur_id, report_month)
);

alter table public.assembly_whatsapp_deliveries
  add column if not exists reminder_kind text not null default 'secretary';
alter table public.assembly_whatsapp_deliveries
  drop constraint if exists assembly_whatsapp_deliveries_pkey;
alter table public.assembly_whatsapp_deliveries
  add constraint assembly_whatsapp_deliveries_pkey
  primary key (assembly_id, proclamateur_id, report_month, reminder_kind);
alter table public.assembly_whatsapp_deliveries
  drop constraint if exists assembly_whatsapp_deliveries_reminder_kind_check;
alter table public.assembly_whatsapp_deliveries
  add constraint assembly_whatsapp_deliveries_reminder_kind_check
  check (reminder_kind in ('before-month-end', 'after-month-5', 'after-month-10', 'secretary', 'secretary-follow-up', 'manager'));

alter table public.assembly_inbox_messages
  drop constraint if exists assembly_inbox_messages_category_check;
alter table public.assembly_inbox_messages
  add constraint assembly_inbox_messages_category_check
  check (category in ('rapport_personnel', 'rapport_groupe', 'rapport_recu', 'rappel_rapport', 'suivi_pastoral', 'message_personnel'));

alter table public.assembly_memberships enable row level security;
alter table public.app_sync_records enable row level security;
alter table public.assembly_page_permissions enable row level security;
alter table public.assembly_access_requests enable row level security;
alter table public.assembly_member_invitations enable row level security;
alter table public.assembly_member_private_data enable row level security;
alter table public.assembly_emergency_contact_requests enable row level security;
revoke all on public.assembly_member_invitations from anon, authenticated;
alter table public.assembly_inbox_messages enable row level security;
alter table public.assembly_whatsapp_consents enable row level security;
alter table public.assembly_whatsapp_deliveries enable row level security;
alter table public.assembly_report_reminder_actions enable row level security;
alter table public.assembly_report_manual_reminders enable row level security;

drop policy if exists "members can read their assembly memberships" on public.assembly_memberships;
drop policy if exists "members can read assembly records" on public.app_sync_records;
drop policy if exists "members can insert assembly records" on public.app_sync_records;
drop policy if exists "members can update assembly records" on public.app_sync_records;
drop policy if exists "members can read their page permissions" on public.assembly_page_permissions;

create policy "members can read their assembly memberships"
  on public.assembly_memberships for select
  using (user_id = auth.uid());

create policy "members can read assembly records"
  on public.app_sync_records for select
  using (exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = app_sync_records.assembly_id
      and membership.user_id = auth.uid()
  ));

create policy "members can insert assembly records"
  on public.app_sync_records for insert
  with check (exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = app_sync_records.assembly_id
      and membership.user_id = auth.uid()
  ));

create policy "members can update assembly records"
  on public.app_sync_records for update
  using (exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = app_sync_records.assembly_id
      and membership.user_id = auth.uid()
  ));

create or replace function public.revoke_access_for_removed_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  removed_user_id uuid;
  affected_reports jsonb;
  affected_report record;
begin
  if new.database_name <> 'ProclamateursDB'
    or new.store_name <> 'proclamateurs'
    or new.deleted_at is null
    or pg_trigger_depth() > 1 then
    return new;
  end if;

  if auth.uid() is not null and not exists (
    select 1 from public.assembly_memberships actor
    where actor.assembly_id = new.assembly_id
      and actor.user_id = auth.uid()
      and actor.role in ('owner', 'coordinateur', 'secretaire')
  ) then
    raise exception 'Seul un administrateur peut retirer une fiche de membre.';
  end if;

  delete from public.assembly_member_invitations
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  delete from public.assembly_page_permissions permission
  using public.assembly_memberships membership
  where membership.assembly_id = new.assembly_id
    and membership.proclamateur_id = new.record_id
    and permission.assembly_id = membership.assembly_id
    and permission.user_id = membership.user_id;

  delete from public.assembly_access_requests request
  using public.assembly_memberships membership
  where membership.assembly_id = new.assembly_id
    and membership.proclamateur_id = new.record_id
    and request.assembly_id = membership.assembly_id
    and request.user_id = membership.user_id;

  delete from public.assembly_emergency_contact_requests request
  using public.assembly_memberships membership
  where membership.assembly_id = new.assembly_id
    and membership.proclamateur_id = new.record_id
    and request.assembly_id = membership.assembly_id
    and request.user_id = membership.user_id;

  delete from public.assembly_member_private_data
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  select membership.user_id
  into removed_user_id
  from public.assembly_memberships membership
  where membership.assembly_id = new.assembly_id
    and membership.proclamateur_id = new.record_id;

  update public.app_sync_records leader
  set payload = leader.payload || jsonb_build_object(
        'leaderId', case when leader.payload->>'leaderId' = new.record_id then '' else coalesce(leader.payload->>'leaderId', '') end,
        'leaderName', case when leader.payload->>'leaderId' = new.record_id then '' else coalesce(leader.payload->>'leaderName', '') end,
        'adjointId', case when leader.payload->>'adjointId' = new.record_id then '' else coalesce(leader.payload->>'adjointId', '') end,
        'adjointName', case when leader.payload->>'adjointId' = new.record_id then '' else coalesce(leader.payload->>'adjointName', '') end,
        'hiddenMemberIds', coalesce((
          select jsonb_agg(to_jsonb(hidden_member.value))
          from jsonb_array_elements_text(
            case
              when jsonb_typeof(leader.payload->'hiddenMemberIds') = 'array'
                then leader.payload->'hiddenMemberIds'
              else '[]'::jsonb
            end
          ) as hidden_member(value)
          where hidden_member.value <> new.record_id
        ), '[]'::jsonb)
      ),
      updated_at = now()
  where leader.assembly_id = new.assembly_id
    and leader.database_name = 'ProclamateursDB'
    and leader.store_name = 'groupLeaders'
    and leader.deleted_at is null
    and (
      leader.payload->>'leaderId' = new.record_id
      or leader.payload->>'adjointId' = new.record_id
      or exists (
        select 1
        from jsonb_array_elements_text(
          case
            when jsonb_typeof(leader.payload->'hiddenMemberIds') = 'array'
              then leader.payload->'hiddenMemberIds'
            else '[]'::jsonb
          end
        ) as hidden_member(value)
        where hidden_member.value = new.record_id
      )
    );

  select coalesce(jsonb_agg(jsonb_build_object('month', report_group.report_month, 'group', report_group.group_name)), '[]'::jsonb)
  into affected_reports
  from (
    select distinct
      coalesce(report.payload->>'month', substring(report.record_id from '^([0-9]{4}-[0-9]{2})_')) as report_month,
      coalesce(nullif(trim(report.payload->>'groupe'), ''), nullif(trim(new.payload->>'groupe'), '')) as group_name
    from public.app_sync_records report
    where report.assembly_id = new.assembly_id
      and report.database_name = 'ProclamateursDB'
      and report.store_name = 'detailPredication'
      and report.deleted_at is null
      and coalesce(
        nullif(report.payload->>'proclamateurId', ''),
        substring(report.record_id from '^[^_]+_(.*)$')
      ) = new.record_id
    union
    select distinct
      message.reference_month as report_month,
      coalesce(nullif(trim(message.metadata->>'groupe'), ''), nullif(trim(new.payload->>'groupe'), '')) as group_name
    from public.assembly_inbox_messages message
    where message.assembly_id = new.assembly_id
      and message.category in ('rapport_groupe', 'rappel_rapport')
      and message.reference_month ~ '^[0-9]{4}-[0-9]{2}$'
      and (
        lower(trim(coalesce(message.metadata->>'groupe', ''))) =
          lower(trim(coalesce(new.payload->>'groupe', '')))
        or message.metadata->'pendingMembers' @> jsonb_build_array(jsonb_build_object('proclamateurId', new.record_id))
        or message.metadata->'pendingMembers' @> jsonb_build_array(jsonb_build_object(
          'name',
          coalesce(
            nullif(trim(concat_ws(' ', new.payload->>'nom', new.payload->>'postnom', new.payload->>'prenom')), ''),
            new.record_id
          )
        ))
      )
  ) report_group
  where report_group.report_month ~ '^[0-9]{4}-[0-9]{2}$'
    and report_group.group_name is not null;

  update public.app_sync_records report
  set deleted_at = now(),
      payload = '{}'::jsonb,
      updated_at = now()
  where report.assembly_id = new.assembly_id
    and report.database_name = 'ProclamateursDB'
    and report.store_name = 'detailPredication'
    and report.deleted_at is null
    and coalesce(
      nullif(report.payload->>'proclamateurId', ''),
      substring(report.record_id from '^[^_]+_(.*)$')
    ) = new.record_id;

  for affected_report in
    select report_group.value->>'month' as report_month,
      report_group.value->>'group' as group_name
    from jsonb_array_elements(affected_reports) as report_group(value)
  loop
    perform public.refresh_assembly_group_report_message(
      new.assembly_id,
      affected_report.report_month,
      affected_report.group_name
    );
  end loop;

  update public.app_sync_records linked_record
  set deleted_at = now(),
      payload = '{}'::jsonb,
      updated_at = now()
  where linked_record.assembly_id = new.assembly_id
    and linked_record.database_name = 'ProclamateursDB'
    and linked_record.store_name in ('pionniersAuxiliaire', 'permanentCandidatures')
    and linked_record.deleted_at is null
    and coalesce(
      nullif(linked_record.payload->>'proclamateurId', ''),
      linked_record.record_id
    ) = new.record_id;

  delete from public.assembly_whatsapp_consents
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  delete from public.assembly_whatsapp_deliveries
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  delete from public.assembly_report_manual_reminders
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  delete from public.assembly_report_reminder_actions
  where assembly_id = new.assembly_id and triggered_by = removed_user_id;

  delete from public.assembly_action_requests
  where assembly_id = new.assembly_id and user_id = removed_user_id;

  delete from public.assembly_inbox_messages
  where assembly_id = new.assembly_id
    and (
      recipient_user_id = removed_user_id
      or metadata->>'senderUserId' = removed_user_id::text
    );

  delete from public.assembly_memberships
  where assembly_id = new.assembly_id and proclamateur_id = new.record_id;

  if removed_user_id is not null and not exists (
    select 1
    from public.assembly_memberships membership
    where membership.user_id = removed_user_id
  ) then
    insert into public.assembly_auth_deletion_queue (assembly_id, user_id, requested_at, last_error)
    values (new.assembly_id, removed_user_id, now(), null)
    on conflict (assembly_id, user_id) do update
      set requested_at = excluded.requested_at,
          last_error = null;
  end if;

  update public.app_sync_records member_record
  set payload = '{}'::jsonb,
      updated_at = now()
  where member_record.assembly_id = new.assembly_id
    and member_record.database_name = 'ProclamateursDB'
    and member_record.store_name = 'proclamateurs'
    and member_record.record_id = new.record_id
    and member_record.deleted_at is not null
    and member_record.payload <> '{}'::jsonb;

  return new;
end;
$$;

drop trigger if exists revoke_access_for_removed_member on public.app_sync_records;
create trigger revoke_access_for_removed_member
  after insert or update on public.app_sync_records
  for each row execute function public.revoke_access_for_removed_member();

create policy "members can read their page permissions"
  on public.assembly_page_permissions for select
  using (user_id = auth.uid());

drop policy if exists "users can read their access requests" on public.assembly_access_requests;
create policy "users can read their access requests"
  on public.assembly_access_requests for select
  using (user_id = auth.uid());

drop policy if exists "users can read their inbox messages" on public.assembly_inbox_messages;
create policy "users can read their inbox messages"
  on public.assembly_inbox_messages for select
  using (
    recipient_user_id = auth.uid()
    and exists (
      select 1 from public.assembly_memberships membership
      where membership.assembly_id = assembly_inbox_messages.assembly_id
        and membership.user_id = auth.uid()
    )
    and (category <> 'rappel_rapport' or read_at is null)
  );

grant select on public.assembly_inbox_messages to authenticated;

drop policy if exists "members can read their own WhatsApp consent" on public.assembly_whatsapp_consents;
create policy "members can read their own WhatsApp consent"
  on public.assembly_whatsapp_consents for select
  using (
    exists (
      select 1 from public.assembly_memberships membership
      where membership.assembly_id = assembly_whatsapp_consents.assembly_id
        and membership.user_id = auth.uid()
        and membership.proclamateur_id = assembly_whatsapp_consents.proclamateur_id
    )
  );

revoke all on public.assembly_whatsapp_consents from anon, authenticated;
grant select on public.assembly_whatsapp_consents to authenticated;
revoke all on public.assembly_whatsapp_deliveries from anon, authenticated;
grant all on public.assembly_whatsapp_consents, public.assembly_whatsapp_deliveries to service_role;
revoke all on public.assembly_report_reminder_actions from anon, authenticated;
grant all on public.assembly_report_reminder_actions to service_role;
revoke all on public.assembly_report_manual_reminders from anon, authenticated;
grant all on public.assembly_report_manual_reminders to service_role;

create index if not exists app_sync_records_assembly_idx
  on public.app_sync_records (assembly_id, updated_at);

create index if not exists assembly_inbox_recipient_idx
  on public.assembly_inbox_messages (assembly_id, recipient_user_id, created_at desc);

-- Required for immediate cross-device updates through Supabase Realtime.
do $$
begin
  alter publication supabase_realtime add table public.app_sync_records;
exception
  when duplicate_object then null;
end;
$$;

create or replace function public.has_assembly_action_permission(
  target_assembly_id text,
  target_action_key text
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.assembly_action_requests request
    where request.assembly_id = target_assembly_id
      and request.user_id = auth.uid()
      and request.action_key = target_action_key
      and request.status = 'approved'
  );
$$;

revoke all on function public.has_assembly_action_permission(text, text) from public;
grant execute on function public.has_assembly_action_permission(text, text) to authenticated;

create or replace function public.can_access_sync_store(target_assembly_id text, target_store_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid()
      and membership.role in ('owner', 'coordinateur', 'secretaire')
  )
  or exists (
    select 1
    from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and split_part(permission.page_key, ':', 1) = case target_store_name
        when 'proclamateurs' then 'proclamateurs'
        when 'detailPredication' then 'rapports'
        when 'pionniersAuxiliaire' then 'souscription'
        when 'permanentCandidatures' then 'souscription'
        when 'attendance' then 'assistance'
        when 'visites' then 'programmation'
        when 'epreuves' then 'programmation'
        when 'formations' then 'programmation'
        when 'groupLeaders' then 'programmation'
        when 'tasks' then 'taches'
        when 'pioneerEncouragementReport' then 'pdf'
        else ''
      end
  )
  or (
    target_store_name = 'groupLeaders'
    and exists (
      select 1 from public.assembly_page_permissions permission
      where permission.assembly_id = target_assembly_id
        and permission.user_id = auth.uid()
        and split_part(permission.page_key, ':', 1) in ('rapports', 'programmation')
    )
  )
  or (
    target_store_name = 'proclamateurs'
    and (
      exists (
        select 1 from public.assembly_memberships membership
        where membership.assembly_id = target_assembly_id
          and membership.user_id = auth.uid()
          and membership.role in ('assistant', 'ancien')
      )
      or exists (
        select 1 from public.assembly_page_permissions permission
        where permission.assembly_id = target_assembly_id
          and permission.user_id = auth.uid()
          and (
            split_part(permission.page_key, ':', 1) = 'rapports'
            or permission.page_key = 'proclamateurs:elder'
          )
      )
    )
  )
  or (
    target_store_name = 'detailPredication'
    and public.has_assembly_action_permission(target_assembly_id, 'rapports:saisie-tous')
  )
  or (
    target_store_name = 'proclamateurs'
    and public.has_assembly_action_permission(target_assembly_id, 'rapports:saisie-tous')
  );
$$;

revoke all on function public.can_access_sync_store(text, text) from public;
grant execute on function public.can_access_sync_store(text, text) to authenticated;

create or replace function public.can_access_report_sync_record(
  target_assembly_id text,
  target_record_id text,
  target_payload jsonb,
  operation text
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  caller_role text;
  caller_proclamateur_id text;
  caller_group text;
  target_proclamateur_id text;
  target_group text;
  caller_manages_group boolean := false;
  caller_has_all_reports boolean := false;
  caller_is_elder boolean := false;
  caller_can_enter_all_reports boolean := false;
begin
  select membership.role, membership.proclamateur_id
  into caller_role, caller_proclamateur_id
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();

  select exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key = 'rapports:all'
  ) into caller_has_all_reports;

  select caller_role = 'ancien' or exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key = 'proclamateurs:elder'
  ) into caller_is_elder;

  caller_can_enter_all_reports := public.has_assembly_action_permission(target_assembly_id, 'rapports:saisie-tous');
  if caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
    or caller_has_all_reports then
    return true;
  end if;
  if operation = 'read' and caller_can_enter_all_reports then
    return true;
  end if;
  if operation = 'insert' and caller_can_enter_all_reports then
    return true;
  end if;
  if caller_proclamateur_id is null then return false; end if;

  target_proclamateur_id := coalesce(
    nullif(target_payload->>'proclamateurId', ''),
    substring(target_record_id from '^[^_]+_(.*)$'),
    ''
  );
  if target_proclamateur_id = '' then return false; end if;

  if target_proclamateur_id = caller_proclamateur_id then
    return operation in ('read', 'insert', 'update');
  end if;

  select nullif(trim(person.payload->>'groupe'), '')
  into caller_group
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = caller_proclamateur_id
    and person.deleted_at is null
  limit 1;
  if caller_group is null then return false; end if;

  select nullif(trim(person.payload->>'groupe'), '')
  into target_group
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = target_proclamateur_id
    and person.deleted_at is null
  limit 1;
  target_group := coalesce(nullif(trim(target_payload->>'groupe'), ''), target_group);
  if target_group is null or lower(target_group) <> lower(caller_group) then return false; end if;

  select exists (
    select 1 from public.app_sync_records leaders
    where leaders.assembly_id = target_assembly_id
      and leaders.database_name = 'ProclamateursDB'
      and leaders.store_name = 'groupLeaders'
      and leaders.deleted_at is null
      and lower(trim(leaders.payload->>'group')) = lower(caller_group)
      and caller_proclamateur_id in (leaders.payload->>'leaderId', leaders.payload->>'adjointId')
  ) into caller_manages_group;

  if operation = 'read' then
    return caller_manages_group or caller_role = 'assistant' or caller_is_elder;
  end if;
  return (caller_manages_group or caller_role = 'assistant' or caller_is_elder)
    and operation in ('insert', 'update');
end;
$$;

revoke all on function public.can_access_report_sync_record(text, text, jsonb, text) from public;
grant execute on function public.can_access_report_sync_record(text, text, jsonb, text) to authenticated;

create or replace function public.can_edit_proclamateurs(target_assembly_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid()
      and membership.role in ('owner', 'coordinateur', 'secretaire')
  )
  or exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key in ('proclamateurs', 'proclamateurs:maj', 'proclamateurs:import')
  );
$$;

revoke all on function public.can_edit_proclamateurs(text) from public;
grant execute on function public.can_edit_proclamateurs(text) to authenticated;

drop policy if exists "members can read assembly records" on public.app_sync_records;
drop policy if exists "members can insert assembly records" on public.app_sync_records;
drop policy if exists "members can update assembly records" on public.app_sync_records;
drop policy if exists "members can read permitted assembly records" on public.app_sync_records;
drop policy if exists "members can insert permitted assembly records" on public.app_sync_records;
drop policy if exists "members can update permitted assembly records" on public.app_sync_records;

create policy "members can read permitted assembly records"
  on public.app_sync_records for select
  using (
    public.can_access_sync_store(assembly_id, store_name)
    and (
      store_name <> 'detailPredication'
      or public.can_access_report_sync_record(assembly_id, record_id, payload, 'read')
    )
  );

create policy "members can insert permitted assembly records"
  on public.app_sync_records for insert
  with check (
    user_id = auth.uid()
    and public.can_access_sync_store(assembly_id, store_name)
    and (store_name <> 'proclamateurs' or public.can_edit_proclamateurs(assembly_id))
    and (
      store_name <> 'detailPredication'
      or public.can_access_report_sync_record(assembly_id, record_id, payload, 'insert')
    )
  );

create policy "members can update permitted assembly records"
  on public.app_sync_records for update
  using (
    public.can_access_sync_store(assembly_id, store_name)
    and (store_name <> 'proclamateurs' or public.can_edit_proclamateurs(assembly_id))
    and (
      store_name <> 'detailPredication'
      or public.can_access_report_sync_record(assembly_id, record_id, payload, 'update')
    )
  )
  with check (
    user_id = auth.uid()
    and public.can_access_sync_store(assembly_id, store_name)
    and (store_name <> 'proclamateurs' or public.can_edit_proclamateurs(assembly_id))
    and (
      store_name <> 'detailPredication'
      or public.can_access_report_sync_record(assembly_id, record_id, payload, 'update')
    )
  );

create or replace function public.write_assembly_inbox_message(
  target_assembly_id text,
  target_user_id uuid,
  target_category text,
  target_title text,
  target_body text,
  target_month text,
  target_dedupe_key text,
  target_metadata jsonb default '{}'::jsonb
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.assembly_inbox_messages (
    assembly_id, recipient_user_id, category, title, body,
    reference_month, dedupe_key, metadata, created_at, updated_at, read_at
  )
  values (
    target_assembly_id, target_user_id, target_category, target_title, target_body,
    target_month, target_dedupe_key, coalesce(target_metadata, '{}'::jsonb), now(), now(), null
  )
  on conflict (assembly_id, recipient_user_id, dedupe_key) do update
    set category = excluded.category,
        title = excluded.title,
        body = excluded.body,
        reference_month = excluded.reference_month,
        metadata = excluded.metadata,
        updated_at = now(),
        read_at = case
          when assembly_inbox_messages.title is distinct from excluded.title
            or assembly_inbox_messages.body is distinct from excluded.body
            or assembly_inbox_messages.metadata is distinct from excluded.metadata
            then null
          else assembly_inbox_messages.read_at
        end;
$$;

revoke all on function public.write_assembly_inbox_message(text, uuid, text, text, text, text, text, jsonb) from public;

create or replace function public.refresh_assembly_group_report_message(
  target_assembly_id text,
  target_month text,
  target_group text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  total_members integer;
  submitted_members integer;
  pending_members jsonb;
  manager record;
  group_key text;
  message_body text;
begin
  group_key := lower(trim(coalesce(target_group, '')));
  if group_key = '' or target_month !~ '^[0-9]{4}-[0-9]{2}$' then return; end if;

  select count(*)::integer
  into total_members
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.deleted_at is null
    and lower(trim(coalesce(person.payload->>'groupe', ''))) = group_key;

  select count(distinct coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')))::integer
  into submitted_members
  from public.app_sync_records report
  join public.app_sync_records person
    on person.assembly_id = report.assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$'))
    and person.deleted_at is null
  where report.assembly_id = target_assembly_id
    and report.database_name = 'ProclamateursDB'
    and report.store_name = 'detailPredication'
    and report.deleted_at is null
    and report.payload->>'month' = target_month
    and lower(trim(coalesce(person.payload->>'groupe', report.payload->>'groupe', ''))) = group_key;

  select coalesce(
    jsonb_agg(jsonb_build_object(
      'proclamateurId', pending.member_id,
      'name', pending.member_name
    ) order by lower(pending.member_name), pending.member_name),
    '[]'::jsonb
  )
  into pending_members
  from (
    select person.record_id as member_id,
      coalesce(
      nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
      person.record_id
      ) as member_name
    from public.app_sync_records person
    where person.assembly_id = target_assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.deleted_at is null
      and lower(trim(coalesce(person.payload->>'groupe', ''))) = group_key
      and not exists (
        select 1
        from public.app_sync_records report
        where report.assembly_id = target_assembly_id
          and report.database_name = 'ProclamateursDB'
          and report.store_name = 'detailPredication'
          and report.deleted_at is null
          and report.payload->>'month' = target_month
          and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
      )
  ) pending;

  message_body := format(
    '%s, nous espérons que vous vous portez bien, ainsi que votre famille. Bilan du groupe %s pour %s : %s proclamateur(s) sur %s ont remis leur rapport.%s Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
    public.assembly_report_greeting(),
    target_group,
    public.assembly_report_month_label(target_month),
    coalesce(submitted_members, 0),
    coalesce(total_members, 0),
    case
      when coalesce(total_members, 0) - coalesce(submitted_members, 0) <= 0
        then E'\nTous les rapports ont été remis.'
      else E'\nRapports encore attendus (' ||
        (coalesce(total_members, 0) - coalesce(submitted_members, 0))::text ||
        E'). Consultez la liste ci-dessous pour identifier les proclamateurs concernés.' ||
        E'\nMerci d’entrer avec tact en contact avec eux et de les encourager à transmettre leur rapport, de préférence par l’intermédiaire du responsable ou de son adjoint.'
    end
  );

  if total_members = 0 then
    delete from public.assembly_inbox_messages message
    where message.assembly_id = target_assembly_id
      and message.reference_month = target_month
      and message.dedupe_key in (
        'group-report:' || target_month || ':' || group_key,
        'manager-report-reminder:' || target_month || ':' || group_key
      );
    return;
  end if;

  if coalesce(submitted_members, 0) >= total_members then
    update public.assembly_inbox_messages message
    set read_at = now(), updated_at = now()
    where message.assembly_id = target_assembly_id
      and message.category = 'rappel_rapport'
      and message.reference_month = target_month
      and message.dedupe_key = 'manager-report-reminder:' || target_month || ':' || group_key;
  else
    update public.assembly_inbox_messages message
    set body = format(
          '%s, nous espérons que vous vous portez bien, ainsi que votre famille. Rappel : %s rapport(s) du groupe %s pour %s sont encore attendus. Consultez la liste ci-dessous et encouragez courtoisement les proclamateurs concernés à transmettre leur rapport, de préférence au responsable ou à son adjoint. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
          public.assembly_report_greeting(),
          greatest(total_members - coalesce(submitted_members, 0), 0),
          target_group,
          public.assembly_report_month_label(target_month)
        ),
        metadata = message.metadata || jsonb_build_object(
          'attendus', greatest(total_members - coalesce(submitted_members, 0), 0),
          'pendingMembers', coalesce(pending_members, '[]'::jsonb)
        ),
        updated_at = now(),
        read_at = null
    where message.assembly_id = target_assembly_id
      and message.category = 'rappel_rapport'
      and message.reference_month = target_month
      and message.dedupe_key = 'manager-report-reminder:' || target_month || ':' || group_key;
  end if;

  for manager in
    select distinct membership.user_id
    from public.app_sync_records leaders
    join public.assembly_memberships membership
      on membership.assembly_id = target_assembly_id
      and membership.proclamateur_id in (
        nullif(leaders.payload->>'leaderId', ''),
        nullif(leaders.payload->>'adjointId', '')
      )
    where leaders.assembly_id = target_assembly_id
      and leaders.database_name = 'ProclamateursDB'
      and leaders.store_name = 'groupLeaders'
      and leaders.deleted_at is null
      and lower(trim(coalesce(leaders.payload->>'group', ''))) = group_key
  loop
    perform public.write_assembly_inbox_message(
      target_assembly_id,
      manager.user_id,
      'rapport_groupe',
      format('Rapports du groupe %s — %s', target_group, public.assembly_report_month_label(target_month)),
      message_body,
      target_month,
      'group-report:' || target_month || ':' || group_key,
      jsonb_build_object(
        'groupe', target_group,
        'total', total_members,
        'remis', coalesce(submitted_members, 0),
        'attendus', greatest(total_members - coalesce(submitted_members, 0), 0),
        'pendingMembers', coalesce(pending_members, '[]'::jsonb)
      )
    );
  end loop;
end;
$$;

revoke all on function public.refresh_assembly_group_report_message(text, text, text) from public;

create or replace function public.assembly_report_greeting()
returns text
language sql
stable
set search_path = public
as $$
  select case
    when extract(hour from (now() at time zone 'Africa/Kinshasa')) >= 18
      or extract(hour from (now() at time zone 'Africa/Kinshasa')) < 5
      then 'Bonsoir'
    else 'Bonjour'
  end;
$$;

revoke all on function public.assembly_report_greeting() from public, anon, authenticated;

create or replace function public.assembly_report_month_label(target_month text)
returns text
language sql
immutable
set search_path = public
as $$
  select
    case substring(target_month from 6 for 2)
      when '01' then 'janvier'
      when '02' then 'février'
      when '03' then 'mars'
      when '04' then 'avril'
      when '05' then 'mai'
      when '06' then 'juin'
      when '07' then 'juillet'
      when '08' then 'août'
      when '09' then 'septembre'
      when '10' then 'octobre'
      when '11' then 'novembre'
      when '12' then 'décembre'
      else target_month
    end || ' ' || substring(target_month from 1 for 4);
$$;

revoke all on function public.assembly_report_month_label(text) from public, anon, authenticated;

with active_pending_members as (
  select message.id,
    coalesce(
      jsonb_agg(pending.value order by pending.ordinality) filter (where exists (
        select 1
        from public.app_sync_records person
        where person.assembly_id = message.assembly_id
          and person.database_name = 'ProclamateursDB'
          and person.store_name = 'proclamateurs'
          and person.deleted_at is null
          and (
            person.record_id = nullif(pending.value->>'proclamateurId', '')
            or (
              nullif(pending.value->>'proclamateurId', '') is null
              and lower(trim(coalesce(
                nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
                person.record_id
              ))) = lower(trim(coalesce(pending.value->>'name', '')))
            )
          )
      )),
      '[]'::jsonb
    ) as pending_members
  from public.assembly_inbox_messages message
  cross join lateral jsonb_array_elements(
    case
      when jsonb_typeof(message.metadata->'pendingMembers') = 'array'
        then message.metadata->'pendingMembers'
      else '[]'::jsonb
    end
  ) with ordinality as pending(value, ordinality)
  where jsonb_typeof(message.metadata->'pendingMembers') = 'array'
  group by message.id
)
update public.assembly_inbox_messages message
set metadata = jsonb_set(message.metadata, '{pendingMembers}', active_pending_members.pending_members, false),
    updated_at = now()
from active_pending_members
where message.id = active_pending_members.id
  and message.metadata->'pendingMembers' is distinct from active_pending_members.pending_members;

create or replace function public.assembly_report_reminder_text(
  target_assembly_id text,
  target_proclamateur_id text,
  target_month text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  person_payload jsonb;
  group_payload jsonb;
  leader_payload jsonb;
  adjoint_payload jsonb;
  secretary_phones text;
  secretary_contact text;
  member_name text;
  salutation text;
  leader_name text;
  adjoint_name text;
  leader_phone text;
  adjoint_phone text;
  reminder_wording text;
begin
  select person.payload
  into person_payload
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = target_proclamateur_id
    and person.deleted_at is null
  limit 1;

  member_name := coalesce(
    nullif(trim(concat_ws(' ', person_payload->>'nom', person_payload->>'postnom', person_payload->>'prenom')), ''),
    target_proclamateur_id
  );
  salutation := case upper(trim(coalesce(person_payload->>'sexe', '')))
    when 'F' then 'Très chère Sr'
    when 'FEMME' then 'Très chère Sr'
    when 'FÉMININ' then 'Très chère Sr'
    when 'M' then 'Très cher Fr'
    when 'HOMME' then 'Très cher Fr'
    when 'MASCULIN' then 'Très cher Fr'
    else 'Bonjour'
  end;

  select leaders.payload
  into group_payload
  from public.app_sync_records leaders
  where leaders.assembly_id = target_assembly_id
    and leaders.database_name = 'ProclamateursDB'
    and leaders.store_name = 'groupLeaders'
    and leaders.deleted_at is null
    and lower(trim(coalesce(leaders.payload->>'group', ''))) =
        lower(trim(coalesce(person_payload->>'groupe', '')))
  order by leaders.updated_at desc
  limit 1;

  select member.payload
  into leader_payload
  from public.app_sync_records member
  where member.assembly_id = target_assembly_id
    and member.database_name = 'ProclamateursDB'
    and member.store_name = 'proclamateurs'
    and member.record_id = nullif(group_payload->>'leaderId', '')
    and member.deleted_at is null
  limit 1;

  select member.payload
  into adjoint_payload
  from public.app_sync_records member
  where member.assembly_id = target_assembly_id
    and member.database_name = 'ProclamateursDB'
    and member.store_name = 'proclamateurs'
    and member.record_id = nullif(group_payload->>'adjointId', '')
    and member.deleted_at is null
  limit 1;

  leader_name := coalesce(
    nullif(trim(concat_ws(' ', leader_payload->>'nom', leader_payload->>'postnom', leader_payload->>'prenom')), ''),
    nullif(trim(group_payload->>'leaderName'), ''),
    'du groupe'
  );
  adjoint_name := coalesce(
    nullif(trim(concat_ws(' ', adjoint_payload->>'nom', adjoint_payload->>'postnom', adjoint_payload->>'prenom')), ''),
    nullif(trim(group_payload->>'adjointName'), ''),
    'du groupe'
  );
  leader_phone := nullif(trim(leader_payload->>'telephone'), '');
  adjoint_phone := nullif(trim(adjoint_payload->>'telephone'), '');

  select string_agg(distinct nullif(trim(person.payload->>'telephone'), ''), ' / ')
  into secretary_phones
  from public.assembly_memberships secretary
  left join public.app_sync_records person
    on person.assembly_id = secretary.assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = secretary.proclamateur_id
    and person.deleted_at is null
  where secretary.assembly_id = target_assembly_id
    and secretary.role = 'secretaire';

  secretary_contact := case
    when secretary_phones is null then 'le secrétariat (numéro non renseigné)'
    when position(' / ' in secretary_phones) > 0 then 'le secrétariat aux numéros ' || secretary_phones
    else 'le secrétariat au numéro ' || secretary_phones
  end;

  reminder_wording := case
    when mod(hashtext(target_proclamateur_id || target_month), 2) = 0 then
      format('Votre rapport d’activité de prédication pour %s n’a pas encore été reçu. Merci de le transmettre dès que possible', public.assembly_report_month_label(target_month))
    else
      format('Nous n’avons pas encore reçu votre rapport d’activité de prédication pour %s. Nous vous prions de bien vouloir le transmettre dès que possible', public.assembly_report_month_label(target_month))
  end;

  return format(
    '%s%s %s, nous espérons que vous vous portez bien, ainsi que votre famille. %s à votre responsable %s%s ou à son adjoint %s%s. Il est préférable de passer par le responsable ou son adjoint. À défaut, vous pouvez le remettre %s. Merci aussi pour les rapports des mois précédents déjà transmis. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
    public.assembly_report_greeting(),
    case when salutation = 'Bonjour' then '' else ', ' || salutation end,
    member_name,
    reminder_wording,
    leader_name,
    case when leader_phone is null then '' else ' — ' || leader_phone end,
    adjoint_name,
    case when adjoint_phone is null then '' else ' — ' || adjoint_phone end,
    secretary_contact
  );
end;
$$;

revoke all on function public.assembly_report_reminder_text(text, text, text) from public, anon, authenticated;

create or replace function public.get_assembly_secretary_contact(target_assembly_id text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  secretary_phones text;
begin
  select membership.role
  into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();

  if caller_role is null then
    raise exception 'Votre compte n’est pas associé à cette assemblée';
  end if;
  if caller_role not in ('owner', 'coordinateur', 'secretaire', 'responsable_predication') then
    raise exception 'Accès secrétariat requis';
  end if;

  select string_agg(distinct nullif(trim(person.payload->>'telephone'), ''), ' / ')
  into secretary_phones
  from public.assembly_memberships secretary
  join public.app_sync_records person
    on person.assembly_id = secretary.assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = secretary.proclamateur_id
    and person.deleted_at is null
  where secretary.assembly_id = target_assembly_id
    and secretary.role = 'secretaire';

  return secretary_phones;
end;
$$;

revoke all on function public.get_assembly_secretary_contact(text) from public, anon;
grant execute on function public.get_assembly_secretary_contact(text) to authenticated;

create or replace function public.get_assembly_report_reminder_status(
  target_assembly_id text,
  target_month text,
  target_group text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  reminder_rows jsonb;
begin
  select membership.role
  into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();

  if caller_role is null then
    raise exception 'Votre compte n’est pas associé à cette assemblée';
  end if;
  if caller_role not in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
    and not public.has_assembly_action_permission(target_assembly_id, 'rapports:absents')
    and not public.has_assembly_action_permission(target_assembly_id, 'rapports:rappels') then
    raise exception 'Accès secrétariat requis';
  end if;
  if target_month !~ '^[0-9]{4}-[0-9]{2}$' then
    raise exception 'Le mois du rapport est invalide';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'proclamateurId', person.record_id,
      'memberName', coalesce(
        nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
        person.record_id
      ),
      'group', nullif(trim(person.payload->>'groupe'), ''),
      'reminderSent',
        exists (
          select 1
          from public.assembly_report_manual_reminders manual
          where manual.assembly_id = target_assembly_id
            and manual.proclamateur_id = person.record_id
            and manual.report_month = target_month
        )
        or exists (
          select 1
          from public.assembly_whatsapp_deliveries delivery
          where delivery.assembly_id = target_assembly_id
            and delivery.proclamateur_id = person.record_id
            and delivery.report_month = target_month
            and delivery.status = 'sent'
        )
        or exists (
          select 1
          from public.assembly_inbox_messages message
          where message.assembly_id = target_assembly_id
            and message.category = 'rappel_rapport'
            and message.reference_month = target_month
            and message.metadata->>'proclamateurId' = person.record_id
        )
    )
    order by lower(coalesce(
      nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
      person.record_id
    ))
  ), '[]'::jsonb)
  into reminder_rows
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.deleted_at is null
    and (nullif(trim(target_group), '') is null
      or lower(trim(coalesce(person.payload->>'groupe', ''))) = lower(trim(target_group)))
    and not exists (
      select 1
      from public.app_sync_records report
      where report.assembly_id = target_assembly_id
        and report.database_name = 'ProclamateursDB'
        and report.store_name = 'detailPredication'
        and report.deleted_at is null
        and report.payload->>'month' = target_month
        and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
    );

  return reminder_rows;
end;
$$;

revoke all on function public.get_assembly_report_reminder_status(text, text, text) from public, anon;
grant execute on function public.get_assembly_report_reminder_status(text, text, text) to authenticated;

create or replace function public.record_manual_assembly_report_reminder(
  target_assembly_id text,
  target_month text,
  target_proclamateur_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
begin
  select membership.role
  into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();

  if caller_role is null then
    raise exception 'Votre compte n’est pas associé à cette assemblée';
  end if;
  if caller_role not in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
    and not public.has_assembly_action_permission(target_assembly_id, 'rapports:rappels') then
    raise exception 'Accès secrétariat requis';
  end if;
  if target_month !~ '^[0-9]{4}-[0-9]{2}$' then
    raise exception 'Le mois du rapport est invalide';
  end if;
  if not exists (
    select 1
    from public.app_sync_records person
    where person.assembly_id = target_assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.record_id = target_proclamateur_id
      and person.deleted_at is null
      and not exists (
        select 1
        from public.app_sync_records report
        where report.assembly_id = target_assembly_id
          and report.database_name = 'ProclamateursDB'
          and report.store_name = 'detailPredication'
          and report.deleted_at is null
          and report.payload->>'month' = target_month
          and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = target_proclamateur_id
      )
  ) then
    raise exception 'Ce proclamateur n’est pas en attente de rapport pour le mois choisi';
  end if;

  insert into public.assembly_report_manual_reminders (
    assembly_id, proclamateur_id, report_month, sent_by, sent_at
  )
  values (target_assembly_id, target_proclamateur_id, target_month, auth.uid(), now())
  on conflict (assembly_id, proclamateur_id, report_month) do update
    set sent_by = excluded.sent_by,
        sent_at = excluded.sent_at;

  return jsonb_build_object('recorded', true);
end;
$$;

revoke all on function public.record_manual_assembly_report_reminder(text, text, text) from public, anon;
grant execute on function public.record_manual_assembly_report_reminder(text, text, text) to authenticated;

create or replace function public.get_my_assembly_report_groups(target_assembly_id text, target_month text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  caller_proclamateur_id text;
  result jsonb;
begin
  if target_month !~ '^[0-9]{4}-[0-9]{2}$' then
    raise exception 'Le mois du rapport est invalide';
  end if;
  select membership.role, membership.proclamateur_id
  into caller_role, caller_proclamateur_id
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if caller_role is null then
    raise exception 'Votre compte n’est pas associé à cette assemblée';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'group', groups.group_name,
    'total', groups.total_members,
    'submitted', groups.submitted_members,
    'pending', greatest(groups.total_members - groups.submitted_members, 0),
    'triggeredAt', groups.triggered_at
  ) order by groups.group_name), '[]'::jsonb)
  into result
  from (
    select
      leaders.payload->>'group' as group_name,
      count(distinct person.record_id)::integer as total_members,
      count(distinct report_person.record_id)::integer as submitted_members,
      action.triggered_at
    from public.app_sync_records leaders
    join public.app_sync_records person
      on person.assembly_id = leaders.assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.deleted_at is null
      and lower(trim(coalesce(person.payload->>'groupe', ''))) =
          lower(trim(coalesce(leaders.payload->>'group', '')))
    left join lateral (
      select coalesce(
        nullif(report.payload->>'proclamateurId', ''),
        substring(report.record_id from '^[^_]+_(.*)$')
      ) as proclamateur_id
      from public.app_sync_records report
      where report.assembly_id = leaders.assembly_id
        and report.database_name = 'ProclamateursDB'
        and report.store_name = 'detailPredication'
        and report.deleted_at is null
        and report.payload->>'month' = target_month
        and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
      limit 1
    ) report_match on true
    left join public.app_sync_records report_person
      on report_person.assembly_id = leaders.assembly_id
      and report_person.database_name = 'ProclamateursDB'
      and report_person.store_name = 'proclamateurs'
      and report_person.record_id = report_match.proclamateur_id
      and report_person.deleted_at is null
    left join public.assembly_report_reminder_actions action
      on action.assembly_id = leaders.assembly_id
      and action.report_month = target_month
      and action.group_key = lower(trim(coalesce(leaders.payload->>'group', '')))
    where leaders.assembly_id = target_assembly_id
      and leaders.database_name = 'ProclamateursDB'
      and leaders.store_name = 'groupLeaders'
      and leaders.deleted_at is null
      and (
        caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
        or caller_proclamateur_id in (
          nullif(leaders.payload->>'leaderId', ''),
          nullif(leaders.payload->>'adjointId', '')
        )
      )
    group by leaders.payload->>'group', action.triggered_at
  ) groups;
  return result;
end;
$$;

revoke all on function public.get_my_assembly_report_groups(text, text) from public;
grant execute on function public.get_my_assembly_report_groups(text, text) to authenticated;

drop function if exists public.send_assembly_report_reminders(text, text);

create or replace function public.send_assembly_report_reminders(
  target_assembly_id text,
  target_month text,
  target_group text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  caller_proclamateur_id text;
  caller_user_id uuid := auth.uid();
  caller_is_group_manager boolean := false;
  caller_is_action_delegate boolean := false;
  member_row record;
  group_row record;
  manager_row record;
  proclamation_count integer := 0;
  manager_count integer := 0;
begin
  select role, proclamateur_id
  into caller_role, caller_proclamateur_id
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();
  if caller_role is null then
    raise exception 'Votre compte n’est pas associé à cette assemblée';
  end if;
  if target_month !~ '^[0-9]{4}-[0-9]{2}$' then
    raise exception 'Le mois du rapport est invalide';
  end if;

  if caller_role not in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
    and public.has_assembly_action_permission(target_assembly_id, 'rapports:rappels') then
    if extract(day from (now() at time zone 'Africa/Kinshasa')::date) < 5 then
      raise exception 'L’envoi des rappels est disponible à partir du 5 du mois';
    end if;
    caller_is_action_delegate := true;
  elsif caller_role not in ('owner', 'coordinateur', 'secretaire', 'responsable_predication') then
    if nullif(trim(target_group), '') is null
      or extract(day from (now() at time zone 'Africa/Kinshasa')::date) < 3
      or not exists (
        select 1
        from public.app_sync_records leaders
        where leaders.assembly_id = target_assembly_id
          and leaders.database_name = 'ProclamateursDB'
          and leaders.store_name = 'groupLeaders'
          and leaders.deleted_at is null
          and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(target_group))
          and caller_proclamateur_id in (
            nullif(leaders.payload->>'leaderId', ''),
            nullif(leaders.payload->>'adjointId', '')
          )
      ) then
      raise exception 'Seul le responsable ou son adjoint peut rappeler les membres de son groupe à partir du 3';
    end if;
    caller_is_group_manager := true;
  elsif extract(day from (now() at time zone 'Africa/Kinshasa')::date) < 5 then
    raise exception 'Le secrétariat peut envoyer les rappels à partir du 5 du mois';
  end if;

  if caller_is_group_manager then
    insert into public.assembly_report_reminder_actions (
      assembly_id, report_month, group_key, triggered_by, triggered_at
    )
    values (
      target_assembly_id,
      target_month,
      lower(trim(target_group)),
      caller_user_id,
      now()
    )
    on conflict (assembly_id, report_month, group_key) do update
      set triggered_by = excluded.triggered_by,
          triggered_at = excluded.triggered_at;
  end if;

  for member_row in
    select
      person.record_id as proclamateur_id,
      membership.user_id,
      coalesce(
        nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
        person.record_id
      ) as member_name,
      nullif(trim(person.payload->>'groupe'), '') as group_name
    from public.app_sync_records person
    join public.assembly_memberships membership
      on membership.assembly_id = target_assembly_id
      and membership.proclamateur_id = person.record_id
    where person.assembly_id = target_assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.deleted_at is null
      and (caller_is_group_manager or nullif(trim(target_group), '') is null
        or lower(trim(coalesce(person.payload->>'groupe', ''))) = lower(trim(target_group)))
      and not exists (
        select 1
        from public.app_sync_records report
        where report.assembly_id = target_assembly_id
          and report.database_name = 'ProclamateursDB'
          and report.store_name = 'detailPredication'
          and report.deleted_at is null
          and report.payload->>'month' = target_month
          and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
      )
  loop
    perform public.write_assembly_inbox_message(
      target_assembly_id,
      member_row.user_id,
      'rappel_rapport',
      format('Rappel : rapport de %s attendu', public.assembly_report_month_label(target_month)),
      case when caller_is_group_manager then
        'Votre responsable ou son adjoint vous rappelle courtoisement de transmettre votre rapport. ' ||
        public.assembly_report_reminder_text(target_assembly_id, member_row.proclamateur_id, target_month)
      when caller_is_action_delegate then
        'Un membre autorisé vous rappelle courtoisement de transmettre votre rapport. ' ||
        public.assembly_report_reminder_text(target_assembly_id, member_row.proclamateur_id, target_month)
      else
        'Le secrétariat vous rappelle courtoisement de transmettre votre rapport. ' ||
        public.assembly_report_reminder_text(target_assembly_id, member_row.proclamateur_id, target_month)
      end,
      target_month,
      'report-reminder:' || target_month || ':manual:' || member_row.proclamateur_id,
      jsonb_build_object('proclamateurId', member_row.proclamateur_id, 'groupe', member_row.group_name)
    );
    proclamation_count := proclamation_count + 1;
  end loop;

  for group_row in
    select distinct leaders.payload->>'group' as group_name
    from public.app_sync_records leaders
    where leaders.assembly_id = target_assembly_id
      and leaders.database_name = 'ProclamateursDB'
      and leaders.store_name = 'groupLeaders'
      and leaders.deleted_at is null
      and (caller_is_group_manager or nullif(trim(target_group), '') is null
        or lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(target_group)))
      and exists (
        select 1
        from public.app_sync_records person
        where person.assembly_id = target_assembly_id
          and person.database_name = 'ProclamateursDB'
          and person.store_name = 'proclamateurs'
          and person.deleted_at is null
          and lower(trim(coalesce(person.payload->>'groupe', ''))) = lower(trim(leaders.payload->>'group'))
          and not exists (
            select 1
            from public.app_sync_records report
            where report.assembly_id = target_assembly_id
              and report.database_name = 'ProclamateursDB'
              and report.store_name = 'detailPredication'
              and report.deleted_at is null
              and report.payload->>'month' = target_month
              and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
          )
      )
  loop
    perform public.refresh_assembly_group_report_message(target_assembly_id, target_month, group_row.group_name);
    for manager_row in
      select distinct membership.user_id
      from public.app_sync_records leaders
      join public.assembly_memberships membership
        on membership.assembly_id = target_assembly_id
        and membership.proclamateur_id in (
          nullif(leaders.payload->>'leaderId', ''),
          nullif(leaders.payload->>'adjointId', '')
        )
      where leaders.assembly_id = target_assembly_id
        and leaders.database_name = 'ProclamateursDB'
        and leaders.store_name = 'groupLeaders'
        and leaders.deleted_at is null
        and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(group_row.group_name))
    loop
      perform public.write_assembly_inbox_message(
        target_assembly_id,
        manager_row.user_id,
        'rappel_rapport',
        format('Rappel pour votre groupe — %s', group_row.group_name),
        format('%s, nous espérons que vous vous portez bien, ainsi que votre famille. Des rapports de prédication pour %s (%s) sont encore attendus. Consultez le bilan de votre groupe dans la boîte de messagerie. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.', public.assembly_report_greeting(), group_row.group_name, public.assembly_report_month_label(target_month)),
        target_month,
        'manager-report-reminder:' || target_month || ':' || lower(trim(group_row.group_name)),
        jsonb_build_object('groupe', group_row.group_name)
      );
      manager_count := manager_count + 1;
    end loop;
  end loop;

  return jsonb_build_object('proclamateurs', proclamation_count, 'responsables', manager_count);
end;
$$;

revoke all on function public.send_assembly_report_reminders(text, text, text) from public;
grant execute on function public.send_assembly_report_reminders(text, text, text) to authenticated;

create or replace function public.handle_assembly_report_sync()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  report_month text;
  person_id text;
  person_payload jsonb;
  group_name text;
  member_name text;
  member_user_id uuid;
  courses_count integer;
  manager record;
  report_recipient record;
begin
  if new.database_name <> 'ProclamateursDB'
    or new.store_name <> 'detailPredication' then
    return new;
  end if;

  report_month := coalesce(new.payload->>'month', substring(new.record_id from '^([0-9]{4}-[0-9]{2})_'));
  person_id := coalesce(nullif(new.payload->>'proclamateurId', ''), substring(new.record_id from '^[^_]+_(.*)$'));
  if report_month !~ '^[0-9]{4}-[0-9]{2}$' or coalesce(person_id, '') = '' then return new; end if;

  select person.payload
  into person_payload
  from public.app_sync_records person
  where person.assembly_id = new.assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = person_id
    and person.deleted_at is null
  limit 1;

  group_name := coalesce(nullif(trim(new.payload->>'groupe'), ''), nullif(trim(person_payload->>'groupe'), ''));
  if new.deleted_at is not null then
    update public.assembly_inbox_messages message
    set read_at = now(), updated_at = now()
    where message.assembly_id = new.assembly_id
      and message.reference_month = report_month
      and message.dedupe_key in (
        'report-reminder:' || report_month || ':before-month-end:' || person_id,
        'report-reminder:' || report_month || ':after-month:' || person_id,
        'report-reminder:' || report_month || ':after-month-5:' || person_id,
        'report-reminder:' || report_month || ':after-month-10:' || person_id,
        'report-reminder:' || report_month || ':manual:' || person_id
      );
    delete from public.assembly_inbox_messages message
    where message.assembly_id = new.assembly_id
      and message.reference_month = report_month
      and message.dedupe_key = 'report-response:' || report_month || ':' || person_id;
    if group_name is not null then
      perform public.refresh_assembly_group_report_message(new.assembly_id, report_month, group_name);
    end if;
    return new;
  end if;

  member_name := coalesce(
    nullif(trim(new.payload->>'nom'), ''),
    nullif(trim(concat_ws(' ', person_payload->>'nom', person_payload->>'postnom', person_payload->>'prenom')), ''),
    person_id
  );

  select membership.user_id
  into member_user_id
  from public.assembly_memberships membership
  where membership.assembly_id = new.assembly_id
    and membership.proclamateur_id = person_id
  limit 1;

  if member_user_id is not null then
    perform public.write_assembly_inbox_message(
      new.assembly_id,
      member_user_id,
      'rapport_personnel',
      format('Votre rapport de prédication — %s', public.assembly_report_month_label(report_month)),
      format(
        'Votre rapport de %s est enregistré.%s Cours / études bibliques : %s. Heures : %s.',
        public.assembly_report_month_label(report_month),
        case when coalesce(new.payload->>'aprecher', 'no') = 'yes' then ' Vous avez participé à la prédication.' else '' end,
        coalesce(new.payload->>'coursBiblique', '0'),
        coalesce(new.payload->>'heures', '0')
      ),
      report_month,
      'personal-report:' || report_month || ':' || person_id,
      jsonb_build_object(
        'proclamateurId', person_id,
        'coursBiblique', coalesce(new.payload->>'coursBiblique', '0'),
        'heures', coalesce(new.payload->>'heures', '0'),
        'etudesBibliques', coalesce(new.payload->>'etudesBibliques', '0')
      )
    );
  end if;

  update public.assembly_inbox_messages message
  set read_at = now(), updated_at = now()
  where message.assembly_id = new.assembly_id
    and message.reference_month = report_month
    and message.category = 'rappel_rapport'
    and message.dedupe_key in (
      'report-reminder:' || report_month || ':before-month-end:' || person_id,
      'report-reminder:' || report_month || ':after-month:' || person_id,
      'report-reminder:' || report_month || ':after-month-5:' || person_id,
      'report-reminder:' || report_month || ':after-month-10:' || person_id,
      'report-reminder:' || report_month || ':manual:' || person_id
    );

  for report_recipient in
    select distinct membership.user_id
    from public.assembly_memberships membership
    where membership.assembly_id = new.assembly_id
      and (
        membership.role = 'secretaire'
        or membership.proclamateur_id in (
          select nullif(leaders.payload->>'leaderId', '')
          from public.app_sync_records leaders
          where leaders.assembly_id = new.assembly_id
            and leaders.database_name = 'ProclamateursDB'
            and leaders.store_name = 'groupLeaders'
            and leaders.deleted_at is null
            and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(coalesce(group_name, '')))
          union
          select nullif(leaders.payload->>'adjointId', '')
          from public.app_sync_records leaders
          where leaders.assembly_id = new.assembly_id
            and leaders.database_name = 'ProclamateursDB'
            and leaders.store_name = 'groupLeaders'
            and leaders.deleted_at is null
            and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(coalesce(group_name, '')))
        )
      )
  loop
    perform public.write_assembly_inbox_message(
      new.assembly_id,
      report_recipient.user_id,
      'rapport_recu',
      format('Rapport reçu — %s', member_name),
      format(
        'Rapport de prédication de %s reçu pour %s.%sGroupe : %s. Participation : %s. Cours / études bibliques : %s. Heures : %s.',
        member_name,
        public.assembly_report_month_label(report_month),
        E'\n',
        coalesce(group_name, 'Non renseigné'),
        case when coalesce(new.payload->>'aprecher', 'no') = 'yes' then 'a prêché' else 'n’a pas prêché' end,
        coalesce(new.payload->>'coursBiblique', '0'),
        coalesce(new.payload->>'heures', '0')
      ),
      report_month,
      'report-response:' || report_month || ':' || person_id,
      jsonb_build_object(
        'proclamateurId', person_id,
        'groupe', group_name,
        'heures', coalesce(new.payload->>'heures', '0'),
        'coursBiblique', coalesce(new.payload->>'coursBiblique', '0'),
        'etudesBibliques', coalesce(new.payload->>'etudesBibliques', '0')
      )
    );
  end loop;

  if group_name is not null then
    perform public.refresh_assembly_group_report_message(new.assembly_id, report_month, group_name);
  end if;

  courses_count := case
    when coalesce(new.payload->>'coursBiblique', '') ~ '^[0-9]+$'
      then (new.payload->>'coursBiblique')::integer
    else 0
  end;

  if group_name is not null and courses_count = 0 then
    for manager in
      select distinct membership.user_id
      from public.app_sync_records leaders
      join public.assembly_memberships membership
        on membership.assembly_id = new.assembly_id
        and membership.proclamateur_id in (
          nullif(leaders.payload->>'leaderId', ''),
          nullif(leaders.payload->>'adjointId', '')
        )
      where leaders.assembly_id = new.assembly_id
        and leaders.database_name = 'ProclamateursDB'
        and leaders.store_name = 'groupLeaders'
        and leaders.deleted_at is null
        and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(group_name))
    loop
      perform public.write_assembly_inbox_message(
        new.assembly_id,
        manager.user_id,
        'suivi_pastoral',
        format('Accompagnement pastoral à prévoir — %s', member_name),
        format(
          '%s a indiqué 0 cours biblique(s) dans son rapport de %s. Le responsable et son adjoint sont invités à lui rendre une visite pastorale et à l’aider à commencer un cours biblique.',
          member_name,
          public.assembly_report_month_label(report_month)
        ),
        report_month,
        'pastoral-follow-up:' || report_month || ':' || person_id,
        jsonb_build_object('proclamateurId', person_id, 'groupe', group_name, 'resolved', false)
      );
    end loop;
  elsif group_name is not null then
    update public.assembly_inbox_messages message
    set title = format('Suivi biblique actualisé — %s', member_name),
        body = format('%s a indiqué %s cours biblique(s) dans son rapport de %s. Le suivi pastoral lié à ce rapport est actualisé.', member_name, courses_count, public.assembly_report_month_label(report_month)),
        metadata = message.metadata || jsonb_build_object('resolved', true),
        read_at = coalesce(message.read_at, now()),
        updated_at = now()
    where message.assembly_id = new.assembly_id
      and message.category = 'suivi_pastoral'
      and message.reference_month = report_month
      and message.dedupe_key = 'pastoral-follow-up:' || report_month || ':' || person_id;
  end if;

  return new;
end;
$$;

revoke all on function public.handle_assembly_report_sync() from public;
drop trigger if exists assembly_report_sync_notifications on public.app_sync_records;
create trigger assembly_report_sync_notifications
  after insert or update on public.app_sync_records
  for each row execute function public.handle_assembly_report_sync();

create or replace function public.mark_assembly_inbox_message_read(
  target_assembly_id text,
  target_message_id bigint
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.assembly_inbox_messages
  set read_at = coalesce(read_at, now())
  where assembly_id = target_assembly_id
    and id = target_message_id
    and recipient_user_id = auth.uid();
  return found;
end;
$$;

revoke all on function public.mark_assembly_inbox_message_read(text, bigint) from public;
grant execute on function public.mark_assembly_inbox_message_read(text, bigint) to authenticated;

create or replace function public.get_my_assembly_whatsapp_consent(target_assembly_id text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  member_id text;
  member_phone text;
  has_phone boolean;
  is_consented boolean;
begin
  select membership.proclamateur_id
  into member_id
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if member_id is null then
    return jsonb_build_object('available', false, 'hasPhone', false, 'consented', false);
  end if;

  select nullif(trim(person.payload->>'telephone'), '')
  into member_phone
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = member_id
    and person.deleted_at is null
  limit 1;

  has_phone := member_phone is not null;
  select coalesce(consent.consented and consent.consented_phone = member_phone, false)
  into is_consented
  from public.assembly_whatsapp_consents consent
  where consent.assembly_id = target_assembly_id
    and consent.proclamateur_id = member_id;

  return jsonb_build_object(
    'available', true,
    'hasPhone', coalesce(has_phone, false),
    'consented', coalesce(is_consented, false)
  );
end;
$$;

revoke all on function public.get_my_assembly_whatsapp_consent(text) from public;
grant execute on function public.get_my_assembly_whatsapp_consent(text) to authenticated;

create or replace function public.set_my_assembly_whatsapp_consent(
  target_assembly_id text,
  target_consented boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  member_id text;
  member_phone text;
  has_phone boolean;
begin
  select membership.proclamateur_id
  into member_id
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if member_id is null then
    raise exception 'Associez d’abord ce compte à votre fiche de proclamateur';
  end if;

  select nullif(trim(person.payload->>'telephone'), '')
  into member_phone
  from public.app_sync_records person
  where person.assembly_id = target_assembly_id
    and person.database_name = 'ProclamateursDB'
    and person.store_name = 'proclamateurs'
    and person.record_id = member_id
    and person.deleted_at is null
  limit 1;
  has_phone := member_phone is not null;
  if target_consented and not coalesce(has_phone, false) then
    raise exception 'Ajoutez d’abord un numéro de téléphone à votre fiche';
  end if;

  insert into public.assembly_whatsapp_consents (
    assembly_id, proclamateur_id, consented, consented_phone, consented_at, revoked_at, updated_at
  )
  values (
    target_assembly_id,
    member_id,
    target_consented,
    case when target_consented then member_phone else null end,
    case when target_consented then now() else null end,
    case when target_consented then null else now() end,
    now()
  )
  on conflict (assembly_id, proclamateur_id) do update
    set consented = excluded.consented,
        consented_phone = case
          when excluded.consented then excluded.consented_phone
          else assembly_whatsapp_consents.consented_phone
        end,
        consented_at = case
          when excluded.consented then now()
          else assembly_whatsapp_consents.consented_at
        end,
        revoked_at = case when excluded.consented then null else now() end,
        updated_at = now();
  return jsonb_build_object('consented', target_consented);
end;
$$;

revoke all on function public.set_my_assembly_whatsapp_consent(text, boolean) from public;
grant execute on function public.set_my_assembly_whatsapp_consent(text, boolean) to authenticated;

drop function if exists public.claim_assembly_whatsapp_delivery(text, text, text);

create or replace function public.claim_assembly_whatsapp_delivery(
  target_assembly_id text,
  target_proclamateur_id text,
  target_month text,
  target_reminder_kind text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  claimed_id text;
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role requis';
  end if;
  if target_reminder_kind not in ('before-month-end', 'after-month-5', 'after-month-10', 'secretary', 'secretary-follow-up', 'manager') then
    raise exception 'Type de rappel WhatsApp invalide';
  end if;

  insert into public.assembly_whatsapp_deliveries (
    assembly_id, proclamateur_id, report_month, reminder_kind, status, created_at, updated_at
  )
  values (target_assembly_id, target_proclamateur_id, target_month, target_reminder_kind, 'queued', now(), now())
  on conflict (assembly_id, proclamateur_id, report_month, reminder_kind) do update
    set status = 'queued', error_message = null, updated_at = now()
    where assembly_whatsapp_deliveries.status = 'failed'
  returning proclamateur_id into claimed_id;

  return claimed_id is not null;
end;
$$;

revoke all on function public.claim_assembly_whatsapp_delivery(text, text, text, text) from public;
grant execute on function public.claim_assembly_whatsapp_delivery(text, text, text, text) to service_role;

drop function if exists public.finish_assembly_whatsapp_delivery(text, text, text, text, text, text);
create or replace function public.finish_assembly_whatsapp_delivery(
  target_assembly_id text,
  target_proclamateur_id text,
  target_month text,
  target_reminder_kind text,
  target_status text,
  target_provider_message_id text default null,
  target_error_message text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role requis';
  end if;
  if target_reminder_kind not in ('before-month-end', 'after-month-5', 'after-month-10', 'secretary', 'secretary-follow-up', 'manager') then
    raise exception 'Type de rappel WhatsApp invalide';
  end if;
  if target_status not in ('sent', 'failed') then
    raise exception 'État de livraison invalide';
  end if;

  update public.assembly_whatsapp_deliveries
  set status = target_status,
      provider_message_id = target_provider_message_id,
      error_message = left(target_error_message, 500),
      updated_at = now()
  where assembly_id = target_assembly_id
    and proclamateur_id = target_proclamateur_id
    and report_month = target_month
    and reminder_kind = target_reminder_kind;
end;
$$;

revoke all on function public.finish_assembly_whatsapp_delivery(text, text, text, text, text, text, text) from public;
grant execute on function public.finish_assembly_whatsapp_delivery(text, text, text, text, text, text, text) to service_role;

drop function if exists public.manage_assembly_user(text, text, text[]);

drop function if exists public.issue_assembly_member_invitation(text, text);

create or replace function public.issue_assembly_member_invitation(
  target_assembly_id text,
  target_proclamateur_id text,
  target_email text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  invitation_token text;
  existing_user_id uuid;
begin
  select role into caller_role
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();

  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  if nullif(trim(target_email), '') is null or position('@' in trim(target_email)) < 2 then
    raise exception 'Saisissez une adresse e-mail valide pour le membre.';
  end if;

  if not exists (
    select 1
    from public.app_sync_records person
    where person.assembly_id = target_assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.record_id = trim(target_proclamateur_id)
      and person.deleted_at is null
  ) then
    raise exception 'Cette fiche de membre est introuvable ou inactive dans les données synchronisées.';
  end if;

  perform pg_advisory_xact_lock(hashtext(target_assembly_id), hashtext(trim(target_proclamateur_id)));

  if exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.proclamateur_id = trim(target_proclamateur_id)
  ) then
    raise exception 'Un compte est déjà associé à cette fiche de membre.';
  end if;

  select account.id
  into existing_user_id
  from auth.users account
  where lower(account.email) = lower(trim(target_email))
  limit 1;

  if existing_user_id is not null then
    if exists (
      select 1 from public.assembly_memberships membership
      where membership.assembly_id = target_assembly_id
        and membership.user_id = existing_user_id
    ) then
      raise exception 'Cette adresse est déjà associée à un autre proclamateur de l’assemblée.';
    end if;

    if exists (
      select 1 from public.assembly_auth_deletion_queue pending
      where pending.user_id = existing_user_id
    ) then
      return 'account-deletion-pending';
    end if;

    insert into public.assembly_memberships (assembly_id, user_id, role, proclamateur_id)
    values (target_assembly_id, existing_user_id, 'proclamateur', trim(target_proclamateur_id));

    insert into public.assembly_page_permissions (assembly_id, user_id, page_key)
    values (target_assembly_id, existing_user_id, 'rapports:details')
    on conflict (assembly_id, user_id, page_key) do nothing;

    delete from public.assembly_auth_deletion_queue
    where assembly_id = target_assembly_id and user_id = existing_user_id;

    return 'existing-account-linked';
  end if;

  delete from public.assembly_member_invitations
  where assembly_id = target_assembly_id
    and proclamateur_id = trim(target_proclamateur_id);

  invitation_token := gen_random_uuid()::text || gen_random_uuid()::text;
  insert into public.assembly_member_invitations (token, assembly_id, proclamateur_id, target_email, created_by, expires_at)
  values (invitation_token, target_assembly_id, trim(target_proclamateur_id), lower(trim(target_email)), auth.uid(), now() + interval '7 days');

  return invitation_token;
end;
$$;

revoke all on function public.issue_assembly_member_invitation(text, text, text) from public;
grant execute on function public.issue_assembly_member_invitation(text, text, text) to authenticated;

drop function if exists public.validate_assembly_member_invitation(text);

create or replace function public.validate_assembly_member_invitation(target_token text, target_email text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  return jsonb_build_object(
    'valid',
    exists (
      select 1
      from public.assembly_member_invitations invitation
      join public.app_sync_records person
        on person.assembly_id = invitation.assembly_id
       and person.database_name = 'ProclamateursDB'
       and person.store_name = 'proclamateurs'
       and person.record_id = invitation.proclamateur_id
       and person.deleted_at is null
      where invitation.token = trim(coalesce($1, ''))
        and invitation.expires_at > now()
        and invitation.target_email is not null
        and not exists (
          select 1 from public.assembly_memberships membership
          where membership.assembly_id = invitation.assembly_id
            and membership.proclamateur_id = invitation.proclamateur_id
        )
        and (
          nullif(trim(coalesce($2, '')), '') is null
          or invitation.target_email = lower(trim($2))
        )
    )
  );
end;
$$;

revoke all on function public.validate_assembly_member_invitation(text, text) from public;
grant execute on function public.validate_assembly_member_invitation(text, text) to anon, authenticated;

create or replace function public.attach_invited_assembly_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  invitation_assembly_id text;
  invitation_proclamateur_id text;
begin
  delete from public.assembly_member_invitations invitation
  where invitation.token = coalesce(new.raw_user_meta_data->>'assembly_invitation', '')
    and invitation.expires_at > now()
    and invitation.target_email = lower(trim(coalesce(new.email, '')))
    and exists (
      select 1 from public.app_sync_records person
      where person.assembly_id = invitation.assembly_id
        and person.database_name = 'ProclamateursDB'
        and person.store_name = 'proclamateurs'
        and person.record_id = invitation.proclamateur_id
        and person.deleted_at is null
    )
  returning invitation.assembly_id, invitation.proclamateur_id
  into invitation_assembly_id, invitation_proclamateur_id;

  if invitation_assembly_id is null or invitation_proclamateur_id is null then
    raise exception 'Inscription réservée aux membres disposant d’un lien d’invitation valide.';
  end if;

  perform pg_advisory_xact_lock(hashtext(invitation_assembly_id), hashtext(invitation_proclamateur_id));

  if exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = invitation_assembly_id
      and membership.proclamateur_id = invitation_proclamateur_id
  ) then
    raise exception 'Cette fiche de membre possède déjà un compte.';
  end if;

  insert into public.assembly_memberships (assembly_id, user_id, role, proclamateur_id)
  values (invitation_assembly_id, new.id, 'proclamateur', invitation_proclamateur_id);

  insert into public.assembly_page_permissions (assembly_id, user_id, page_key)
  values (invitation_assembly_id, new.id, 'rapports:details');

  return new;
end;
$$;

drop trigger if exists attach_invited_assembly_member on auth.users;
create trigger attach_invited_assembly_member
  after insert on auth.users
  for each row execute function public.attach_invited_assembly_member();

create or replace function public.manage_assembly_user(
  target_email text,
  target_role text,
  target_pages text[],
  target_proclamateur_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  target_user_id uuid;
begin
  select role into caller_role
  from public.assembly_memberships
  where assembly_id = '55954' and user_id = auth.uid();

  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  if target_role not in ('coordinateur', 'secretaire', 'proclamateur', 'assistant', 'ancien', 'responsable_predication') then
    raise exception 'Rôle invalide';
  end if;

  if nullif(trim(target_proclamateur_id), '') is null or not exists (
    select 1
    from public.app_sync_records person
    where person.assembly_id = '55954'
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.record_id = trim(target_proclamateur_id)
      and person.deleted_at is null
  ) then
    raise exception 'Associez ce compte à une fiche de membre effective synchronisée.';
  end if;

  perform pg_advisory_xact_lock(hashtext('55954'), hashtext(trim(target_proclamateur_id)));

  select id into target_user_id
  from auth.users
  where lower(email) = lower(trim(target_email));

  if target_user_id is null then
    raise exception 'Utilisateur introuvable. Il doit d’abord créer son compte.';
  end if;

  if exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = '55954'
      and membership.proclamateur_id = trim(target_proclamateur_id)
      and membership.user_id <> target_user_id
  ) then
    raise exception 'Cette fiche de membre est déjà associée à un autre compte.';
  end if;

  insert into public.assembly_memberships (assembly_id, user_id, role, proclamateur_id)
  values ('55954', target_user_id, target_role, nullif(trim(target_proclamateur_id), ''))
  on conflict (assembly_id, user_id) do update
    set role = excluded.role, proclamateur_id = excluded.proclamateur_id;

  delete from public.assembly_member_invitations
  where assembly_id = '55954' and proclamateur_id = trim(target_proclamateur_id);

  delete from public.assembly_page_permissions
  where assembly_id = '55954' and user_id = target_user_id;

  insert into public.assembly_page_permissions (assembly_id, user_id, page_key)
  select '55954', target_user_id, page_key
  from unnest(coalesce(target_pages, array[]::text[])) as page_key;

  if 'proclamateurs:contact' = any(coalesce(target_pages, array[]::text[])) then
    update public.assembly_emergency_contact_requests
    set status = 'approved', updated_at = now()
    where assembly_id = '55954' and user_id = target_user_id and status = 'pending';
  end if;

  update public.assembly_access_requests
  set status = 'approved', updated_at = now()
  where assembly_id = '55954' and user_id = target_user_id;

  return jsonb_build_object('user_id', target_user_id, 'role', target_role, 'pages', target_pages);
end;
$$;

revoke all on function public.manage_assembly_user(text, text, text[], text) from public;
grant execute on function public.manage_assembly_user(text, text, text[], text) to authenticated;

create or replace function public.request_assembly_access(target_assembly_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.assembly_access_requests (assembly_id, user_id, status, updated_at)
  values (target_assembly_id, auth.uid(), 'pending', now())
  on conflict (assembly_id, user_id) do update set status = 'pending', updated_at = now();
  return jsonb_build_object('status', 'pending');
end;
$$;

revoke all on function public.request_assembly_access(text) from public;
grant execute on function public.request_assembly_access(text) to authenticated;

create or replace function public.list_assembly_access(target_assembly_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  result jsonb;
begin
  select role into caller_role from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;
  select jsonb_build_object(
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', request.user_id, 'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'status', request.status, 'created_at', request.created_at
    ) order by request.created_at desc)
    from public.assembly_access_requests request join auth.users account on account.id = request.user_id
    where request.assembly_id = target_assembly_id and request.status = 'pending'), '[]'::jsonb),
    'contact_requests', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', request.user_id, 'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'created_at', request.created_at
    ) order by request.created_at)
    from public.assembly_emergency_contact_requests request join auth.users account on account.id = request.user_id
    where request.assembly_id = target_assembly_id and request.status = 'pending'), '[]'::jsonb),
    'users', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', membership.user_id, 'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'role', membership.role,
      'proclamateur_id', membership.proclamateur_id,
      'pages', coalesce((select jsonb_agg(permission.page_key order by permission.page_key) from public.assembly_page_permissions permission where permission.assembly_id = target_assembly_id and permission.user_id = membership.user_id), '[]'::jsonb)
    ) order by account.email)
    from public.assembly_memberships membership join auth.users account on account.id = membership.user_id
    where membership.assembly_id = target_assembly_id), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.list_assembly_access(text) from public;
grant execute on function public.list_assembly_access(text) to authenticated;

create or replace function public.revoke_assembly_user(target_assembly_id text, target_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare caller_role text;
begin
  select role into caller_role from public.assembly_memberships where assembly_id = target_assembly_id and user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then raise exception 'Accès administrateur requis'; end if;
  if target_user_id = auth.uid() then raise exception 'Vous ne pouvez pas retirer votre propre accès'; end if;
  delete from public.assembly_page_permissions where assembly_id = target_assembly_id and user_id = target_user_id;
  delete from public.assembly_memberships where assembly_id = target_assembly_id and user_id = target_user_id;
  update public.assembly_access_requests set status = 'rejected', updated_at = now() where assembly_id = target_assembly_id and user_id = target_user_id;
  return jsonb_build_object('revoked', true);
end;
$$;

revoke all on function public.revoke_assembly_user(text, uuid) from public;
grant execute on function public.revoke_assembly_user(text, uuid) to authenticated;

create or replace function public.refresh_assembly_report_reminders()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  local_today date := (now() at time zone 'Africa/Kinshasa')::date;
  report_month text;
  reminder_kind text;
  assembly_row record;
  member_row record;
  group_row record;
  pastoral_row record;
  manager_row record;
begin
  if extract(day from local_today) = 3 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'manager-summary';
  elsif extract(day from local_today) = 4 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'manager-follow-up';
  elsif extract(day from local_today) = 5 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'after-month-5';
  elsif extract(day from local_today) = 10 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'after-month-10';
  elsif local_today = (date_trunc('month', local_today::timestamp) + interval '1 month')::date - 3 then
    report_month := to_char(local_today, 'YYYY-MM');
    reminder_kind := 'before-month-end';
  else
    return;
  end if;

  for assembly_row in
    select distinct membership.assembly_id
    from public.assembly_memberships membership
  loop
    for member_row in
      select
        membership.user_id,
        person.record_id as proclamateur_id,
        coalesce(
          nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
          person.record_id
        ) as member_name,
        person.payload->>'sexe' as sex
      from public.app_sync_records person
      join public.assembly_memberships membership
        on membership.assembly_id = assembly_row.assembly_id
        and membership.proclamateur_id = person.record_id
      where person.assembly_id = assembly_row.assembly_id
        and person.database_name = 'ProclamateursDB'
        and person.store_name = 'proclamateurs'
        and person.deleted_at is null
        and reminder_kind in ('before-month-end', 'after-month-5', 'after-month-10')
        and (
          reminder_kind = 'before-month-end'
          or not exists (
          select 1
          from public.app_sync_records report
          where report.assembly_id = assembly_row.assembly_id
            and report.database_name = 'ProclamateursDB'
            and report.store_name = 'detailPredication'
            and report.deleted_at is null
            and report.payload->>'month' = report_month
            and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
          )
        )
    loop
      perform public.write_assembly_inbox_message(
        assembly_row.assembly_id,
        member_row.user_id,
        'rappel_rapport',
        case reminder_kind
          when 'before-month-end' then format('Préparez votre rapport de %s', public.assembly_report_month_label(report_month))
          when 'after-month-5' then format('Rappel du 5 : rapport de %s attendu', public.assembly_report_month_label(report_month))
          when 'after-month-10' then format('Dernier rappel automatique : rapport de %s attendu', public.assembly_report_month_label(report_month))
          else format('Rappel : rapport de %s attendu', public.assembly_report_month_label(report_month))
        end,
        case reminder_kind
          when 'before-month-end' then format(
            '%s%s %s, nous espérons que vous vous portez bien, ainsi que votre famille. La fin du mois approche. Pensez à préparer votre rapport d’activité de prédication de %s. Vous pourrez le transmettre dès que le mois sera terminé, de préférence à votre responsable ou à son adjoint. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
            public.assembly_report_greeting(),
            case upper(trim(coalesce(member_row.sex, '')))
              when 'F' then ', Très chère Sr'
              when 'FEMME' then ', Très chère Sr'
              when 'FÉMININ' then ', Très chère Sr'
              when 'M' then ', Très cher Fr'
              when 'HOMME' then ', Très cher Fr'
              when 'MASCULIN' then ', Très cher Fr'
              else ''
            end,
            member_row.member_name,
            public.assembly_report_month_label(report_month)
          )
          when 'after-month-5' then
            public.assembly_report_reminder_text(
              assembly_row.assembly_id,
              member_row.proclamateur_id,
              report_month
            )
          else
            public.assembly_report_reminder_text(
              assembly_row.assembly_id,
              member_row.proclamateur_id,
              report_month
            )
        end,
        report_month,
        'report-reminder:' || report_month || ':' || reminder_kind || ':' || member_row.proclamateur_id,
        jsonb_build_object('proclamateurId', member_row.proclamateur_id, 'reminderKind', reminder_kind)
      );
    end loop;

    if reminder_kind in ('manager-summary', 'manager-follow-up') then
      for group_row in
      select distinct leaders.payload->>'group' as group_name
      from public.app_sync_records leaders
      where leaders.assembly_id = assembly_row.assembly_id
        and leaders.database_name = 'ProclamateursDB'
        and leaders.store_name = 'groupLeaders'
        and leaders.deleted_at is null
        and nullif(trim(leaders.payload->>'group'), '') is not null
    loop
      if reminder_kind = 'manager-summary' then
        perform public.refresh_assembly_group_report_message(
          assembly_row.assembly_id,
          report_month,
          group_row.group_name
        );
      elsif not exists (
        select 1
        from public.assembly_report_reminder_actions action
        where action.assembly_id = assembly_row.assembly_id
          and action.report_month = report_month
          and action.group_key = lower(trim(group_row.group_name))
      ) and exists (
        select 1
        from public.app_sync_records person
        where person.assembly_id = assembly_row.assembly_id
          and person.database_name = 'ProclamateursDB'
          and person.store_name = 'proclamateurs'
          and person.deleted_at is null
          and lower(trim(coalesce(person.payload->>'groupe', ''))) = lower(trim(group_row.group_name))
          and not exists (
            select 1
            from public.app_sync_records report
            where report.assembly_id = assembly_row.assembly_id
              and report.database_name = 'ProclamateursDB'
              and report.store_name = 'detailPredication'
              and report.deleted_at is null
              and report.payload->>'month' = report_month
              and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
          )
      ) then
        for manager_row in
          select distinct membership.user_id
          from public.app_sync_records leaders
          join public.assembly_memberships membership
            on membership.assembly_id = assembly_row.assembly_id
            and membership.proclamateur_id in (
              nullif(leaders.payload->>'leaderId', ''),
              nullif(leaders.payload->>'adjointId', '')
            )
          where leaders.assembly_id = assembly_row.assembly_id
            and leaders.database_name = 'ProclamateursDB'
            and leaders.store_name = 'groupLeaders'
            and leaders.deleted_at is null
            and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(group_row.group_name))
        loop
          perform public.write_assembly_inbox_message(
            assembly_row.assembly_id,
            manager_row.user_id,
            'rappel_rapport',
            format('Rappel aux responsables — groupe %s', group_row.group_name),
            format(
              '%s, nous espérons que vous vous portez bien, ainsi que votre famille. Le bilan du %s indiquait des rapports encore attendus dans votre groupe (%s). Consultez la liste ci-dessous et, si ce n’est pas déjà fait, merci de contacter courtoisement les proclamateurs concernés et de leur rappeler de transmettre leur rapport. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
              public.assembly_report_greeting(),
              public.assembly_report_month_label(report_month),
              group_row.group_name
            ),
            report_month,
            'manager-follow-up:' || report_month || ':' || lower(trim(group_row.group_name)),
            jsonb_build_object(
              'groupe', group_row.group_name,
              'reminderKind', reminder_kind,
              'pendingMembers', (
                select coalesce(
                  jsonb_agg(jsonb_build_object(
                    'proclamateurId', pending.member_id,
                    'name', pending.member_name
                  ) order by lower(pending.member_name), pending.member_name),
                  '[]'::jsonb
                )
                from (
                  select person.record_id as member_id,
                    coalesce(
                    nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
                    person.record_id
                    ) as member_name
                  from public.app_sync_records person
                  where person.assembly_id = assembly_row.assembly_id
                    and person.database_name = 'ProclamateursDB'
                    and person.store_name = 'proclamateurs'
                    and person.deleted_at is null
                    and lower(trim(coalesce(person.payload->>'groupe', ''))) = lower(trim(group_row.group_name))
                    and not exists (
                      select 1
                      from public.app_sync_records report
                      where report.assembly_id = assembly_row.assembly_id
                        and report.database_name = 'ProclamateursDB'
                        and report.store_name = 'detailPredication'
                        and report.deleted_at is null
                        and report.payload->>'month' = report_month
                        and coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) = person.record_id
                    )
                ) pending
              )
            )
          );
        end loop;
      end if;
      end loop;
    end if;

    if reminder_kind = 'after-month-5' then
      for pastoral_row in
        select
          coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$')) as proclamateur_id,
          coalesce(
            nullif(trim(report.payload->>'nom'), ''),
            nullif(trim(concat_ws(' ', person.payload->>'nom', person.payload->>'postnom', person.payload->>'prenom')), ''),
            person.record_id
          ) as member_name,
          coalesce(nullif(trim(report.payload->>'groupe'), ''), person.payload->>'groupe') as group_name
        from public.app_sync_records report
        join public.app_sync_records person
          on person.assembly_id = report.assembly_id
          and person.database_name = 'ProclamateursDB'
          and person.store_name = 'proclamateurs'
          and person.record_id = coalesce(nullif(report.payload->>'proclamateurId', ''), substring(report.record_id from '^[^_]+_(.*)$'))
          and person.deleted_at is null
        where report.assembly_id = assembly_row.assembly_id
          and report.database_name = 'ProclamateursDB'
          and report.store_name = 'detailPredication'
          and report.deleted_at is null
          and report.payload->>'month' = report_month
          and coalesce(report.payload->>'coursBiblique', '0') = '0'
      loop
        for manager_row in
          select distinct membership.user_id
          from public.app_sync_records leaders
          join public.assembly_memberships membership
            on membership.assembly_id = assembly_row.assembly_id
            and membership.proclamateur_id in (
              nullif(leaders.payload->>'leaderId', ''),
              nullif(leaders.payload->>'adjointId', '')
            )
          where leaders.assembly_id = assembly_row.assembly_id
            and leaders.database_name = 'ProclamateursDB'
            and leaders.store_name = 'groupLeaders'
            and leaders.deleted_at is null
            and lower(trim(coalesce(leaders.payload->>'group', ''))) = lower(trim(coalesce(pastoral_row.group_name, '')))
        loop
          perform public.write_assembly_inbox_message(
            assembly_row.assembly_id,
            manager_row.user_id,
            'suivi_pastoral',
            format('Rappel de visite pastorale — %s', pastoral_row.member_name),
            format(
              '%s, nous espérons que vous vous portez bien, ainsi que votre famille. %s a déclaré 0 cours biblique(s) pour %s. Le responsable et son adjoint sont invités à organiser une visite pastorale pour l’aider à commencer un cours biblique. Nous vous souhaitons une bonne suite de temps. Que Jéhovah, notre Dieu, vous protège.',
              public.assembly_report_greeting(),
              pastoral_row.member_name,
              public.assembly_report_month_label(report_month)
            ),
            report_month,
            'pastoral-follow-up:' || report_month || ':' || pastoral_row.proclamateur_id,
            jsonb_build_object('proclamateurId', pastoral_row.proclamateur_id, 'groupe', pastoral_row.group_name, 'resolved', false)
          );
        end loop;
      end loop;
    end if;
  end loop;
end;
$$;

revoke all on function public.refresh_assembly_report_reminders() from public;

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Runs daily at 08:00 in Kinshasa (07:00 UTC); reminders are sent on days 3, 4, 5, 10 and two days before month-end.
do $$
declare
  existing_job record;
begin
  for existing_job in
    select jobid from cron.job where jobname = 'assembly-report-reminders'
  loop
    perform cron.unschedule(existing_job.jobid);
  end loop;
  perform cron.schedule(
    'assembly-report-reminders',
    '0 7 * * *',
    'select public.refresh_assembly_report_reminders();'
  );
end;
$$;

create or replace function public.enqueue_assembly_whatsapp_report_reminders()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  local_today date := (now() at time zone 'Africa/Kinshasa')::date;
  report_month text;
  reminder_kind text;
  supabase_url text;
  service_role_key text;
  pg_net_schema text;
  assembly_row record;
begin
  if extract(day from local_today) = 5 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'after-month-5';
  elsif extract(day from local_today) = 10 then
    report_month := to_char(local_today - interval '1 month', 'YYYY-MM');
    reminder_kind := 'after-month-10';
  elsif local_today = (date_trunc('month', local_today::timestamp) + interval '1 month')::date - 3 then
    report_month := to_char(local_today, 'YYYY-MM');
    reminder_kind := 'before-month-end';
  else
    return;
  end if;

  select secret.decrypted_secret into supabase_url
  from vault.decrypted_secrets secret
  where secret.name = 'assembly_supabase_url'
  limit 1;
  select secret.decrypted_secret into service_role_key
  from vault.decrypted_secrets secret
  where secret.name = 'assembly_supabase_service_role_key'
  limit 1;
  if coalesce(trim(supabase_url), '') = '' or coalesce(trim(service_role_key), '') = '' then
    raise exception 'Ajoutez assembly_supabase_url et assembly_supabase_service_role_key dans Supabase Vault pour activer les envois WhatsApp planifiés';
  end if;

  select namespace.nspname
  into pg_net_schema
  from pg_extension ext
  join pg_namespace namespace on namespace.oid = ext.extnamespace
  where ext.extname = 'pg_net';
  if pg_net_schema is null then
    raise exception 'L’extension pg_net doit être activée pour les rappels WhatsApp planifiés';
  end if;

  for assembly_row in
    select distinct membership.assembly_id
    from public.assembly_memberships membership
  loop
    execute format(
      'select %I.http_post(url := $1, headers := $2, body := $3)',
      pg_net_schema
    )
    using
      rtrim(supabase_url, '/') || '/functions/v1/send-whatsapp-report-reminders',
      jsonb_build_object(
        'Authorization', 'Bearer ' || service_role_key,
        'Content-Type', 'application/json'
      ),
      jsonb_build_object(
        'assemblyId', assembly_row.assembly_id,
        'month', report_month,
        'reminderKind', reminder_kind
      );
  end loop;
end;
$$;

revoke all on function public.enqueue_assembly_whatsapp_report_reminders() from public, anon, authenticated;

do $$
declare
  existing_job record;
begin
  for existing_job in
    select jobid from cron.job where jobname = 'assembly-report-whatsapp-reminders'
  loop
    perform cron.unschedule(existing_job.jobid);
  end loop;
  perform cron.schedule(
    'assembly-report-whatsapp-reminders',
    '0 7 * * *',
    'select public.enqueue_assembly_whatsapp_report_reminders();'
  );
end;
$$;

do $$ 
begin
  alter publication supabase_realtime add table public.assembly_inbox_messages;
exception
  when duplicate_object then null;
end;
$$;

create or replace function public.list_assembly_message_recipients(target_assembly_id text)
  returns jsonb
  language plpgsql
  stable
  security definer
  set search_path = public
  as $$
  declare
    caller_role text;
    caller_member_id text;
    caller_is_manager boolean := false;
    result jsonb;
  begin
    select membership.role, membership.proclamateur_id
    into caller_role, caller_member_id
    from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid();

    if caller_role is null then
      raise exception 'Accès à cette assemblée requis';
    end if;

    caller_is_manager := caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication');
    if not caller_is_manager and nullif(caller_member_id, '') is not null then
      select exists (
        select 1
        from public.app_sync_records leader
        where leader.assembly_id = target_assembly_id
          and leader.database_name = 'ProclamateursDB'
          and leader.store_name = 'groupLeaders'
          and leader.deleted_at is null
          and (
            leader.payload->>'leaderId' = caller_member_id
            or leader.payload->>'adjointId' = caller_member_id
          )
      ) into caller_is_manager;
    end if;

    if not caller_is_manager then
      raise exception 'Seuls les responsables, adjoints et administrateurs peuvent envoyer un message';
    end if;

    select coalesce(jsonb_agg(jsonb_build_object(
      'user_id', membership.user_id,
      'member_id', membership.proclamateur_id,
      'name', trim(coalesce(person.payload->>'nom', '') || ' ' || coalesce(person.payload->>'postnom', '') || ' ' || coalesce(person.payload->>'prenom', '')),
      'group_name', coalesce(person.payload->>'groupe', ''),
      'is_leader', exists (
        select 1 from public.app_sync_records leader
        where leader.assembly_id = target_assembly_id
          and leader.database_name = 'ProclamateursDB'
          and leader.store_name = 'groupLeaders'
          and leader.deleted_at is null
          and leader.payload->>'leaderId' = membership.proclamateur_id
      ),
      'is_adjoint', exists (
        select 1 from public.app_sync_records leader
        where leader.assembly_id = target_assembly_id
          and leader.database_name = 'ProclamateursDB'
          and leader.store_name = 'groupLeaders'
          and leader.deleted_at is null
          and leader.payload->>'adjointId' = membership.proclamateur_id
      )
    ) order by coalesce(person.payload->>'groupe', ''), coalesce(person.payload->>'nom', ''), coalesce(person.payload->>'prenom', '')), '[]'::jsonb)
    into result
    from public.assembly_memberships membership
    join public.app_sync_records person
      on person.assembly_id = target_assembly_id
      and person.database_name = 'ProclamateursDB'
      and person.store_name = 'proclamateurs'
      and person.record_id = membership.proclamateur_id
      and person.deleted_at is null
    where membership.assembly_id = target_assembly_id
      and membership.proclamateur_id is not null;

    return result;
  end;
  $$;

revoke all on function public.list_assembly_message_recipients(text) from public;
grant execute on function public.list_assembly_message_recipients(text) to authenticated;

create or replace function public.send_assembly_custom_message(
    target_assembly_id text,
    target_recipient_user_ids uuid[],
    target_title text,
    target_body text
  )
  returns jsonb
  language plpgsql
  security definer
  set search_path = public
  as $$
  declare
    caller_role text;
    caller_member_id text;
    caller_is_manager boolean := false;
    recipient_id uuid;
    sent_count integer := 0;
    clean_title text;
    clean_body text;
  begin
    clean_title := btrim(coalesce(target_title, ''));
    clean_body := btrim(coalesce(target_body, ''));
    if clean_title = '' then raise exception 'L’objet du message est requis'; end if;
    if clean_body = '' then raise exception 'Le message est requis'; end if;
    if coalesce(array_length(target_recipient_user_ids, 1), 0) = 0 then
      raise exception 'Sélectionnez au moins un destinataire';
    end if;

    select membership.role, membership.proclamateur_id
    into caller_role, caller_member_id
    from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid();
    if caller_role is null then raise exception 'Accès à cette assemblée requis'; end if;

    caller_is_manager := caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication');
    if not caller_is_manager and nullif(caller_member_id, '') is not null then
      select exists (
        select 1
        from public.app_sync_records leader
        where leader.assembly_id = target_assembly_id
          and leader.database_name = 'ProclamateursDB'
          and leader.store_name = 'groupLeaders'
          and leader.deleted_at is null
          and (
            leader.payload->>'leaderId' = caller_member_id
            or leader.payload->>'adjointId' = caller_member_id
          )
      ) into caller_is_manager;
    end if;
    if not caller_is_manager then
      raise exception 'Seuls les responsables, adjoints et administrateurs peuvent envoyer un message';
    end if;

    foreach recipient_id in array target_recipient_user_ids loop
      if exists (
        select 1
        from public.assembly_memberships membership
        where membership.assembly_id = target_assembly_id
          and membership.user_id = recipient_id
          and membership.proclamateur_id is not null
          and exists (
            select 1
            from public.app_sync_records person
            where person.assembly_id = target_assembly_id
              and person.database_name = 'ProclamateursDB'
              and person.store_name = 'proclamateurs'
              and person.record_id = membership.proclamateur_id
              and person.deleted_at is null
          )
      ) then
        perform public.write_assembly_inbox_message(
          target_assembly_id,
          recipient_id,
          'message_personnel',
          clean_title,
          clean_body,
          null,
          'custom:' || recipient_id::text || ':' || extract(epoch from clock_timestamp())::text,
          jsonb_build_object('senderUserId', auth.uid(), 'senderRole', caller_role)
        );
        sent_count := sent_count + 1;
      end if;
    end loop;

    return jsonb_build_object('sent', sent_count);
  end;
  $$;

revoke all on function public.send_assembly_custom_message(text, uuid[], text, text) from public;
grant execute on function public.send_assembly_custom_message(text, uuid[], text, text) to authenticated;

create table if not exists public.assembly_password_reset_requests (
  id uuid primary key default gen_random_uuid(),
  assembly_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  proclamateur_id text,
  member_name text not null default '',
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'sending', 'sent', 'rejected', 'failed', 'expired')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  sent_at timestamptz,
  failure_reason text
);

create index if not exists assembly_password_reset_requests_pending_idx
  on public.assembly_password_reset_requests (assembly_id, created_at)
  where status = 'pending';

create unique index if not exists assembly_password_reset_requests_open_user_idx
  on public.assembly_password_reset_requests (assembly_id, user_id)
  where status in ('pending', 'approved', 'sending');

alter table public.assembly_password_reset_requests enable row level security;
revoke all on public.assembly_password_reset_requests from public, anon, authenticated;
grant all on public.assembly_password_reset_requests to service_role;

create or replace function public.lookup_assembly_password_reset_target(
  target_assembly_id text,
  target_email text
)
returns table (
  user_id uuid,
  email text,
  proclamateur_id text,
  member_name text
)
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  select
    membership.user_id,
    account.email,
    membership.proclamateur_id,
    coalesce(
      nullif(trim(concat_ws(
        ' ',
        member.payload ->> 'nom',
        member.payload ->> 'postnom',
        member.payload ->> 'prenom'
      )), ''),
      nullif(trim(concat_ws(
        ' ',
        account.raw_user_meta_data ->> 'prenom',
        account.raw_user_meta_data ->> 'nom'
      )), ''),
      account.email
    )
  from public.assembly_memberships membership
  join auth.users account on account.id = membership.user_id
  left join public.app_sync_records member
    on member.assembly_id = membership.assembly_id
    and member.database_name = 'ProclamateursDB'
    and member.store_name = 'proclamateurs'
    and member.record_id = membership.proclamateur_id
    and member.deleted_at is null
  where membership.assembly_id = target_assembly_id
    and lower(account.email) = lower(trim(target_email))
  limit 1;
$$;

revoke all on function public.lookup_assembly_password_reset_target(text, text) from public, anon, authenticated;
grant execute on function public.lookup_assembly_password_reset_target(text, text) to service_role;

create or replace function public.consume_assembly_password_reset_approval(
  target_assembly_id text,
  target_user_id uuid,
  target_email text
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  request_id uuid;
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  update public.assembly_password_reset_requests request
  set status = 'sending',
      updated_at = now()
  where request.id = (
    select candidate.id
    from public.assembly_password_reset_requests candidate
    where candidate.assembly_id = target_assembly_id
      and candidate.user_id = target_user_id
      and lower(candidate.email) = lower(trim(target_email))
      and candidate.status = 'approved'
      and candidate.expires_at > now()
    order by candidate.reviewed_at desc, candidate.created_at desc
    limit 1
    for update skip locked
  )
  returning request.id into request_id;

  return request_id;
end;
$$;

revoke all on function public.consume_assembly_password_reset_approval(text, uuid, text) from public, anon, authenticated;
grant execute on function public.consume_assembly_password_reset_approval(text, uuid, text) to service_role;

create or replace function public.finish_assembly_password_reset_email(
  target_request_id uuid,
  delivery_succeeded boolean
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.role() <> 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  update public.assembly_password_reset_requests
  set status = case when delivery_succeeded then 'sent' else 'failed' end,
      updated_at = now(),
      sent_at = case when delivery_succeeded then now() else null end,
      failure_reason = case when delivery_succeeded then null else 'email_delivery_failed' end
  where id = target_request_id
    and status = 'sending';

  if not found then
    raise exception 'Password reset request is not being sent';
  end if;
end;
$$;

revoke all on function public.finish_assembly_password_reset_email(uuid, boolean) from public, anon, authenticated;
grant execute on function public.finish_assembly_password_reset_email(uuid, boolean) to service_role;

create or replace function public.parse_member_birthdate(raw_value text)
returns date
language plpgsql
immutable
set search_path = public
as $$
declare
  normalized text := lower(btrim(raw_value));
  parts text[];
  month_number integer;
begin
  if normalized is null or normalized = '' then
    return null;
  end if;

  if normalized ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    return normalized::date;
  end if;

  parts := regexp_match(normalized, '^([0-9]{1,2})(?:er)?[./-]([0-9]{1,2})[./-]([0-9]{4})$');
  if parts is not null then
    return make_date(parts[3]::integer, parts[2]::integer, parts[1]::integer);
  end if;

  parts := regexp_match(normalized, '^([0-9]{1,2})(?:er)?[[:space:]/.-]+([^[:space:]/.-]+)[[:space:]/.-]+([0-9]{4})$');
  if parts is not null then
    month_number := case parts[2]
      when 'janvier' then 1
      when 'janv' then 1
      when 'fevrier' then 2
      when 'fevr' then 2
      when 'février' then 2
      when 'févr' then 2
      when 'mars' then 3
      when 'avril' then 4
      when 'avr' then 4
      when 'mai' then 5
      when 'juin' then 6
      when 'juillet' then 7
      when 'juil' then 7
      when 'aout' then 8
      when 'août' then 8
      when 'septembre' then 9
      when 'sept' then 9
      when 'octobre' then 10
      when 'oct' then 10
      when 'novembre' then 11
      when 'nov' then 11
      when 'decembre' then 12
      when 'décembre' then 12
      when 'dec' then 12
      when 'déc' then 12
      else null
    end;
    if month_number is not null then
      return make_date(parts[3]::integer, month_number, parts[1]::integer);
    end if;
  end if;

  raise exception 'Format de date de naissance non reconnu: %', raw_value
    using errcode = '22007';
end;
$$;

revoke all on function public.parse_member_birthdate(text) from public, anon, authenticated;

insert into public.assembly_member_private_data (
  assembly_id, proclamateur_id, birthdate, emergency_contact_name, emergency_contact_phone
)
select
  sync_record.assembly_id,
  sync_record.record_id,
  public.parse_member_birthdate(nullif(coalesce(sync_record.payload->>'birthdate', sync_record.payload->>'dateNaissance', sync_record.payload->>'date_naissance', sync_record.payload->>'datenaissance', sync_record.payload->>'datedenaissance', sync_record.payload->>'dateDeNaissance', sync_record.payload->>'date_of_birth', sync_record.payload->>'dateOfBirth', sync_record.payload->>'naissance', sync_record.payload->>'birth', sync_record.payload->>'dob', ''), '')),
  nullif(coalesce(sync_record.payload->>'contactName', sync_record.payload->>'personne_a_contacter', sync_record.payload->>'personneContact', sync_record.payload->>'personne_contact', sync_record.payload->>'personne', sync_record.payload->>'contact_name', sync_record.payload->>'emergencyContactName', sync_record.payload->>'emergency_contact_name', ''), ''),
  nullif(coalesce(sync_record.payload->>'contactPhone', sync_record.payload->>'contact_telephone', sync_record.payload->>'contact_tel', sync_record.payload->>'telephone_contact', sync_record.payload->>'numero_contact', sync_record.payload->>'contactNumber', sync_record.payload->>'emergencyContactPhone', sync_record.payload->>'emergency_contact_phone', sync_record.payload->>'contact', ''), '')
from public.app_sync_records sync_record
where sync_record.database_name = 'ProclamateursDB'
  and sync_record.store_name = 'proclamateurs'
  and sync_record.deleted_at is null
  and (
    sync_record.payload ?| array[
      'birthdate', 'dateNaissance', 'date_naissance', 'datenaissance', 'datedenaissance',
      'dateDeNaissance', 'date_of_birth', 'dateOfBirth', 'naissance', 'birth', 'dob',
      'contactName', 'personne_a_contacter', 'personneContact', 'personne_contact', 'personne',
      'contact_name', 'emergencyContactName', 'emergency_contact_name',
      'contactPhone', 'contact_telephone', 'contact_tel', 'telephone_contact', 'numero_contact',
      'contactNumber', 'emergencyContactPhone', 'emergency_contact_phone', 'contact'
    ]
  )
on conflict (assembly_id, proclamateur_id) do update
set birthdate = coalesce(excluded.birthdate, assembly_member_private_data.birthdate),
    emergency_contact_name = coalesce(excluded.emergency_contact_name, assembly_member_private_data.emergency_contact_name),
    emergency_contact_phone = coalesce(excluded.emergency_contact_phone, assembly_member_private_data.emergency_contact_phone),
    updated_at = now();

insert into public.assembly_member_private_data (assembly_id, proclamateur_id, birthdate)
select
  sync_record.assembly_id,
  coalesce(sync_record.payload->>'frereId', sync_record.payload->>'proclamateurId'),
  public.parse_member_birthdate(nullif(coalesce(sync_record.payload->>'birthdate', sync_record.payload->>'dateNaissance', sync_record.payload->>'date_naissance', sync_record.payload->>'datenaissance', sync_record.payload->>'datedenaissance', sync_record.payload->>'dateDeNaissance', sync_record.payload->>'date_of_birth', sync_record.payload->>'dateOfBirth', sync_record.payload->>'naissance', sync_record.payload->>'birth', sync_record.payload->>'dob', ''), ''))
from public.app_sync_records sync_record
where sync_record.database_name = 'ProgrammationDB'
  and sync_record.store_name = 'epreuves'
  and sync_record.deleted_at is null
  and nullif(coalesce(sync_record.payload->>'frereId', sync_record.payload->>'proclamateurId', ''), '') is not null
  and nullif(coalesce(sync_record.payload->>'birthdate', sync_record.payload->>'dateNaissance', sync_record.payload->>'date_naissance', sync_record.payload->>'datenaissance', sync_record.payload->>'datedenaissance', sync_record.payload->>'dateDeNaissance', sync_record.payload->>'date_of_birth', sync_record.payload->>'dateOfBirth', sync_record.payload->>'naissance', sync_record.payload->>'birth', sync_record.payload->>'dob', ''), '') is not null
on conflict (assembly_id, proclamateur_id) do update
set birthdate = coalesce(assembly_member_private_data.birthdate, excluded.birthdate),
    updated_at = now();

create or replace function public.strip_member_private_data_from_sync_record()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if (new.database_name = 'ProclamateursDB' and new.store_name = 'proclamateurs')
    or (new.database_name = 'ProgrammationDB' and new.store_name = 'epreuves') then
    new.payload := new.payload - array[
      'birthdate', 'age', 'contactName', 'contactPhone',
      'dateNaissance', 'date_naissance', 'datenaissance', 'datedenaissance', 'dateDeNaissance',
      'date_of_birth', 'dateOfBirth', 'naissance', 'birth', 'dob',
      'personne_a_contacter', 'personneContact', 'personne_contact', 'personne',
      'contact_telephone', 'contact_tel', 'telephone_contact', 'numero_contact', 'contactNumber',
      'contact_name', 'emergencyContactName', 'emergency_contact_name',
      'emergencyContactPhone', 'emergency_contact_phone', 'contact'
    ]::text[];
  end if;
  return new;
end;
$$;

drop trigger if exists strip_member_private_data_from_sync_record on public.app_sync_records;
create trigger strip_member_private_data_from_sync_record
  before insert or update on public.app_sync_records
  for each row execute function public.strip_member_private_data_from_sync_record();

update public.app_sync_records
set payload = payload - array[
  'birthdate', 'age', 'contactName', 'contactPhone',
  'dateNaissance', 'date_naissance', 'datenaissance', 'datedenaissance', 'dateDeNaissance',
  'date_of_birth', 'dateOfBirth', 'naissance', 'birth', 'dob',
  'personne_a_contacter', 'personneContact', 'personne_contact', 'personne',
  'contact_telephone', 'contact_tel', 'telephone_contact', 'numero_contact', 'contactNumber',
  'contact_name', 'emergencyContactName', 'emergency_contact_name',
  'emergencyContactPhone', 'emergency_contact_phone', 'contact'
]::text[]
where ((database_name = 'ProclamateursDB' and store_name = 'proclamateurs')
  or (database_name = 'ProgrammationDB' and store_name = 'epreuves'))
  and payload ?| array[
    'birthdate', 'age', 'contactName', 'contactPhone',
    'dateNaissance', 'date_naissance', 'datenaissance', 'datedenaissance', 'dateDeNaissance',
    'date_of_birth', 'dateOfBirth', 'naissance', 'birth', 'dob',
    'personne_a_contacter', 'personneContact', 'personne_contact', 'personne',
    'contact_telephone', 'contact_tel', 'telephone_contact', 'numero_contact', 'contactNumber',
    'contact_name', 'emergencyContactName', 'emergency_contact_name',
    'emergencyContactPhone', 'emergency_contact_phone', 'contact'
  ];

create or replace function public.can_read_member_private_field(
  target_assembly_id text,
  target_proclamateur_id text,
  target_field text
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid()
      and (
        (membership.proclamateur_id = target_proclamateur_id and target_field = 'birthdate')
        or (
          (membership.role = 'ancien' or exists (
            select 1 from public.assembly_page_permissions elder_permission
            where elder_permission.assembly_id = target_assembly_id
              and elder_permission.user_id = auth.uid()
              and elder_permission.page_key = 'proclamateurs:elder'
          ))
          and target_field in ('birthdate', 'emergency')
        )
        or (
          target_field = 'emergency'
          and (
            membership.role = 'ancien'
            or exists (
              select 1 from public.assembly_page_permissions elder_permission
              where elder_permission.assembly_id = target_assembly_id
                and elder_permission.user_id = auth.uid()
                and elder_permission.page_key = 'proclamateurs:elder'
            )
            or exists (
            select 1
            from public.assembly_page_permissions permission
            where permission.assembly_id = target_assembly_id
              and permission.user_id = auth.uid()
              and permission.page_key = 'proclamateurs:contact'
            )
          )
        )
      )
  );
$$;

revoke all on function public.can_read_member_private_field(text, text, text) from public;
grant execute on function public.can_read_member_private_field(text, text, text) to authenticated;

create or replace function public.get_assembly_member_private_data(target_assembly_id text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if not exists (
    select 1 from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.user_id = auth.uid()
  ) then
    raise exception 'Accès membre requis';
  end if;

  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'id', private_data.proclamateur_id,
    'birthdate', case
      when public.can_read_member_private_field(target_assembly_id, private_data.proclamateur_id, 'birthdate')
      then to_char(private_data.birthdate, 'YYYY-MM-DD')
    end,
    'contactName', case
      when public.can_read_member_private_field(target_assembly_id, private_data.proclamateur_id, 'emergency')
      then private_data.emergency_contact_name
    end,
    'contactPhone', case
      when public.can_read_member_private_field(target_assembly_id, private_data.proclamateur_id, 'emergency')
      then private_data.emergency_contact_phone
    end
  ))), '[]'::jsonb)
  into result
  from public.assembly_member_private_data private_data
  where private_data.assembly_id = target_assembly_id
    and (
      public.can_read_member_private_field(target_assembly_id, private_data.proclamateur_id, 'birthdate')
      or public.can_read_member_private_field(target_assembly_id, private_data.proclamateur_id, 'emergency')
    );

  return result;
end;
$$;

revoke all on function public.get_assembly_member_private_data(text) from public;
grant execute on function public.get_assembly_member_private_data(text) to authenticated;

create or replace function public.save_assembly_member_private_data(
  target_assembly_id text,
  target_records jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  caller_proclamateur_id text;
  caller_is_elder boolean;
  caller_can_edit boolean;
  item jsonb;
  target_proclamateur_id text;
  target_exists boolean;
  can_write_birthdate boolean;
  can_write_emergency boolean;
  saved_count integer := 0;
  denied_count integer := 0;
  saved_ids text[] := array[]::text[];
  denied_ids text[] := array[]::text[];
begin
  select membership.role, membership.proclamateur_id
  into caller_role, caller_proclamateur_id
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if caller_role is null then raise exception 'Accès membre requis'; end if;
  caller_can_edit := public.can_edit_proclamateurs(target_assembly_id);
  select caller_role = 'ancien' or exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key = 'proclamateurs:elder'
  ) into caller_is_elder;

  for item in select value from jsonb_array_elements(coalesce(target_records, '[]'::jsonb))
  loop
    target_proclamateur_id := nullif(trim(coalesce(item->>'id', item->>'proclamateur_id', '')), '');
    if target_proclamateur_id is null then continue; end if;

    select exists (
      select 1 from public.app_sync_records sync_record
      where sync_record.assembly_id = target_assembly_id
        and sync_record.database_name = 'ProclamateursDB'
        and sync_record.store_name = 'proclamateurs'
        and sync_record.record_id = target_proclamateur_id
        and sync_record.deleted_at is null
    ) into target_exists;

    can_write_birthdate := caller_can_edit and (caller_is_elder
      or caller_proclamateur_id = target_proclamateur_id
      or not target_exists);
    can_write_emergency := caller_can_edit and (caller_is_elder
      or caller_proclamateur_id = target_proclamateur_id
      or not target_exists
      or exists (
        select 1 from public.assembly_page_permissions permission
        where permission.assembly_id = target_assembly_id
          and permission.user_id = auth.uid()
          and permission.page_key = 'proclamateurs:contact'
      ));

    if (item ? 'birthdate') and not can_write_birthdate then
      denied_count := denied_count + 1;
      denied_ids := array_append(denied_ids, target_proclamateur_id);
    end if;
    if ((item ? 'contactName') or (item ? 'contactPhone')) and not can_write_emergency then
      denied_count := denied_count + 1;
      denied_ids := array_append(denied_ids, target_proclamateur_id);
    end if;

    if ((item ? 'birthdate') and can_write_birthdate)
      or (((item ? 'contactName') or (item ? 'contactPhone')) and can_write_emergency) then
      insert into public.assembly_member_private_data (
        assembly_id, proclamateur_id, birthdate, emergency_contact_name, emergency_contact_phone, updated_at
      )
      values (
        target_assembly_id,
        target_proclamateur_id,
        case when can_write_birthdate and item ? 'birthdate' then public.parse_member_birthdate(nullif(item->>'birthdate', '')) end,
        case when can_write_emergency and item ? 'contactName' then nullif(item->>'contactName', '') end,
        case when can_write_emergency and item ? 'contactPhone' then nullif(item->>'contactPhone', '') end,
        now()
      )
      on conflict (assembly_id, proclamateur_id) do update
      set birthdate = case
            when can_write_birthdate and item ? 'birthdate' then public.parse_member_birthdate(nullif(item->>'birthdate', ''))
            else assembly_member_private_data.birthdate
          end,
          emergency_contact_name = case
            when can_write_emergency and item ? 'contactName' then nullif(item->>'contactName', '')
            else assembly_member_private_data.emergency_contact_name
          end,
          emergency_contact_phone = case
            when can_write_emergency and item ? 'contactPhone' then nullif(item->>'contactPhone', '')
            else assembly_member_private_data.emergency_contact_phone
          end,
          updated_at = now();
      saved_count := saved_count + 1;
      saved_ids := array_append(saved_ids, target_proclamateur_id);
    end if;
  end loop;

  return jsonb_build_object('saved', saved_count, 'denied', denied_count, 'saved_ids', saved_ids, 'denied_ids', denied_ids);
end;
$$;

revoke all on function public.save_assembly_member_private_data(text, jsonb) from public;
grant execute on function public.save_assembly_member_private_data(text, jsonb) to authenticated;

create or replace function public.request_assembly_emergency_contact_access(target_assembly_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
begin
  select membership.role into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if caller_role is null then raise exception 'Accès membre requis'; end if;

  if caller_role = 'ancien' or exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key = 'proclamateurs:contact'
  ) or exists (
    select 1 from public.assembly_page_permissions permission
    where permission.assembly_id = target_assembly_id
      and permission.user_id = auth.uid()
      and permission.page_key = 'proclamateurs:elder'
  ) then
    return jsonb_build_object('status', 'approved');
  end if;

  insert into public.assembly_emergency_contact_requests (assembly_id, user_id, status, updated_at)
  values (target_assembly_id, auth.uid(), 'pending', now())
  on conflict (assembly_id, user_id) do update
    set status = 'pending', updated_at = now();
  return jsonb_build_object('status', 'pending');
end;
$$;

revoke all on function public.request_assembly_emergency_contact_access(text) from public;
grant execute on function public.request_assembly_emergency_contact_access(text) to authenticated;

create or replace function public.list_assembly_emergency_contact_requests(target_assembly_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  result jsonb;
begin
  select membership.role into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'user_id', request.user_id,
    'email', lower(coalesce(account.email, '')),
    'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
    'created_at', request.created_at
  ) order by request.created_at), '[]'::jsonb)
  into result
  from public.assembly_emergency_contact_requests request
  join auth.users account on account.id = request.user_id
  where request.assembly_id = target_assembly_id
    and request.status = 'pending';
  return result;
end;
$$;

revoke all on function public.list_assembly_emergency_contact_requests(text) from public;
grant execute on function public.list_assembly_emergency_contact_requests(text) to authenticated;

create or replace function public.review_assembly_emergency_contact_request(
  target_assembly_id text,
  target_user_id uuid,
  target_decision text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
begin
  select membership.role into caller_role
  from public.assembly_memberships membership
  where membership.assembly_id = target_assembly_id
    and membership.user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Seul le secrétaire ou le coordinateur peut traiter cette demande';
  end if;
  if target_decision not in ('approve', 'reject') then raise exception 'Décision invalide'; end if;
  if not exists (
    select 1 from public.assembly_emergency_contact_requests request
    where request.assembly_id = target_assembly_id
      and request.user_id = target_user_id
      and request.status = 'pending'
  ) then
    raise exception 'Demande de contact d’urgence introuvable ou déjà traitée';
  end if;

  if target_decision = 'approve' then
    insert into public.assembly_page_permissions (assembly_id, user_id, page_key)
    values (target_assembly_id, target_user_id, 'proclamateurs:contact')
    on conflict do nothing;
  end if;
  update public.assembly_emergency_contact_requests
  set status = case when target_decision = 'approve' then 'approved' else 'rejected' end,
      updated_at = now()
  where assembly_id = target_assembly_id and user_id = target_user_id;

  return jsonb_build_object('status', case when target_decision = 'approve' then 'approved' else 'rejected' end);
end;
$$;

revoke all on function public.review_assembly_emergency_contact_request(text, uuid, text) from public;
grant execute on function public.review_assembly_emergency_contact_request(text, uuid, text) to authenticated;

create or replace function public.request_assembly_action(
  target_assembly_id text,
  target_action_key text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  existing_status text;
  action_request_id bigint;
  requester_name text;
  admin_row record;
begin
  if target_action_key not in ('rapports:saisie-tous', 'rapports:absents', 'rapports:rappels') then
    raise exception 'Action demandée invalide';
  end if;

  if not exists (
    select 1 from public.assembly_memberships
    where assembly_id = target_assembly_id and user_id = auth.uid()
  ) then
    raise exception 'Accès à cette assemblée requis';
  end if;

  select status into existing_status
  from public.assembly_action_requests
  where assembly_id = target_assembly_id
    and user_id = auth.uid()
    and action_key = target_action_key
    and status = 'approved';
  if existing_status = 'approved' then
    return jsonb_build_object('status', 'approved');
  end if;

  insert into public.assembly_action_requests (
    assembly_id, user_id, action_key, status, requested_at, reviewed_at, reviewed_by, reviewer_message
  )
  values (
    target_assembly_id, auth.uid(), target_action_key, 'pending', now(), null, null, null
  )
  on conflict (assembly_id, user_id, action_key)
  do update set
    status = 'pending',
    requested_at = now(),
    reviewed_at = null,
    reviewed_by = null,
    reviewer_message = null
  returning id into action_request_id;

  perform public.write_assembly_inbox_message(
    target_assembly_id,
    auth.uid(),
    'suivi_pastoral',
    'Demande envoyée au secrétariat',
    case target_action_key
      when 'rapports:saisie-tous' then 'Votre demande pour saisir les rapports de prédication de plusieurs proclamateurs a été envoyée.'
      when 'rapports:absents' then 'Votre demande pour consulter les proclamateurs qui n’ont pas encore envoyé leur rapport a été envoyée.'
      else 'Votre demande pour envoyer des rappels aux retardataires a été envoyée.'
    end,
    null,
    'action-requester:' || auth.uid()::text || ':' || target_action_key,
    jsonb_build_object('actionKey', target_action_key, 'status', 'pending')
  );

  select trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', ''))
  into requester_name
  from auth.users account
  where account.id = auth.uid();

  for admin_row in
    select membership.user_id
    from public.assembly_memberships membership
    where membership.assembly_id = target_assembly_id
      and membership.role in ('owner', 'coordinateur', 'secretaire')
  loop
    perform public.write_assembly_inbox_message(
      target_assembly_id,
      admin_row.user_id,
      'suivi_pastoral',
      'Nouvelle demande d’autorisation',
      coalesce(nullif(requester_name, ''), 'Un membre') || ' demande : ' ||
        case target_action_key
          when 'rapports:saisie-tous' then 'saisir les rapports de prédication de plusieurs proclamateurs.'
          when 'rapports:absents' then 'voir les proclamateurs qui n’ont pas envoyé leur rapport.'
          else 'envoyer des rappels aux retardataires.'
        end || ' Ouvrez Tableau de bord → Gestion des accès → Demandes d’actions sensibles.',
      null,
      'action-request-admin:' || action_request_id::text || ':' || admin_row.user_id::text,
      jsonb_build_object('requestId', action_request_id, 'actionKey', target_action_key, 'status', 'pending')
    );
  end loop;

  return jsonb_build_object('status', 'pending');
end;
$$;

revoke all on function public.request_assembly_action(text, text) from public;
grant execute on function public.request_assembly_action(text, text) to authenticated;

create or replace function public.get_my_assembly_action_permissions(target_assembly_id text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  caller_role text;
begin
  select role into caller_role
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();

  if caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication') then
    return jsonb_build_object(
      'rapports:saisie-tous', true,
      'rapports:absents', true,
      'rapports:rappels', true,
      'statuses', '{}'::jsonb
    );
  end if;

  return jsonb_build_object(
    'rapports:saisie-tous', public.has_assembly_action_permission(target_assembly_id, 'rapports:saisie-tous'),
    'rapports:absents', public.has_assembly_action_permission(target_assembly_id, 'rapports:absents'),
    'rapports:rappels', public.has_assembly_action_permission(target_assembly_id, 'rapports:rappels'),
    'statuses', coalesce((
    select jsonb_object_agg(action_key, status)
    from public.assembly_action_requests
    where assembly_id = target_assembly_id
      and user_id = auth.uid()
  ), '{}'::jsonb)
  );
end;
$$;

revoke all on function public.get_my_assembly_action_permissions(text) from public;
grant execute on function public.get_my_assembly_action_permissions(text) to authenticated;

create or replace function public.list_assembly_action_requests(target_assembly_id text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  caller_role text;
begin
  select role into caller_role
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();

  if caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', request.id,
      'user_id', request.user_id,
      'action_key', request.action_key,
      'status', request.status,
      'requested_at', request.requested_at,
      'reviewed_at', request.reviewed_at,
      'reviewer_message', request.reviewer_message,
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'email', lower(coalesce(account.email, ''))
    ) order by request.requested_at desc)
    from public.assembly_action_requests request
    join auth.users account on account.id = request.user_id
    where request.assembly_id = target_assembly_id
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.list_assembly_action_requests(text) from public;
grant execute on function public.list_assembly_action_requests(text) to authenticated;

create or replace function public.review_assembly_action_request(
  target_assembly_id text,
  target_request_id bigint,
  target_decision text,
  target_message text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  caller_role text;
  target_record public.assembly_action_requests%rowtype;
  clean_message text;
  action_label text;
begin
  if target_decision not in ('approved', 'rejected') then
    raise exception 'Décision invalide';
  end if;

  select role into caller_role
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();
  if caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  select * into target_record
  from public.assembly_action_requests
  where id = target_request_id and assembly_id = target_assembly_id;
  if target_record.id is null then raise exception 'Demande introuvable'; end if;

  clean_message := btrim(coalesce(target_message, ''));
  update public.assembly_action_requests
  set status = target_decision,
      reviewed_at = now(),
      reviewed_by = auth.uid(),
      reviewer_message = nullif(clean_message, '')
  where id = target_request_id;

  action_label := case target_record.action_key
    when 'rapports:saisie-tous' then 'saisir les rapports de prédication de plusieurs proclamateurs'
    when 'rapports:absents' then 'consulter les proclamateurs qui n’ont pas envoyé leur rapport'
    else 'envoyer des rappels aux retardataires'
  end;

  perform public.write_assembly_inbox_message(
    target_assembly_id,
    target_record.user_id,
    'suivi_pastoral',
    case target_decision when 'approved' then 'Demande d’accès approuvée' else 'Demande d’accès refusée' end,
    case target_decision
      when 'approved' then 'Vous pouvez maintenant ' || action_label || '.'
      else 'Votre demande a été refusée. ' ||
           case when clean_message <> '' then clean_message || ' ' else '' end ||
           'Vous pouvez renouveler la demande ou contacter le secrétaire.'
    end,
    null,
    'action-review:' || target_request_id::text,
    jsonb_build_object(
      'actionKey', target_record.action_key,
      'status', target_decision,
      'reviewerMessage', clean_message
    )
  );

  return jsonb_build_object('status', target_decision);
end;
$$;

revoke all on function public.review_assembly_action_request(text, bigint, text, text) from public;
grant execute on function public.review_assembly_action_request(text, bigint, text, text) to authenticated;

notify pgrst, 'reload schema';
