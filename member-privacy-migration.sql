begin;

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

alter table public.assembly_member_private_data enable row level security;
alter table public.assembly_emergency_contact_requests enable row level security;
revoke all on public.assembly_member_private_data, public.assembly_emergency_contact_requests from public, anon, authenticated;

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
  and sync_record.payload ?| array[
    'birthdate', 'dateNaissance', 'date_naissance', 'datenaissance', 'datedenaissance',
    'dateDeNaissance', 'date_of_birth', 'dateOfBirth', 'naissance', 'birth', 'dob',
    'contactName', 'personne_a_contacter', 'personneContact', 'personne_contact', 'personne',
    'contact_name', 'emergencyContactName', 'emergency_contact_name',
    'contactPhone', 'contact_telephone', 'contact_tel', 'telephone_contact', 'numero_contact',
    'contactNumber', 'emergencyContactPhone', 'emergency_contact_phone', 'contact'
  ]
on conflict (assembly_id, proclamateur_id) do update
set birthdate = coalesce(excluded.birthdate, assembly_member_private_data.birthdate),
    emergency_contact_name = coalesce(excluded.emergency_contact_name, assembly_member_private_data.emergency_contact_name),
    emergency_contact_phone = coalesce(excluded.emergency_contact_phone, assembly_member_private_data.emergency_contact_phone),
    updated_at = now();

insert into public.assembly_member_private_data (assembly_id, proclamateur_id, birthdate)
select
  sync_record.assembly_id,
  coalesce(sync_record.payload->>'frereId', sync_record.payload->>'proclamateurId'),
  public.parse_member_birthdate(nullif(coalesce(sync_record.payload->>'birthdate', sync_record.payload->>'dateNaissance', sync_record.payload->>'date_naissance', sync_record.payload->>'datenaissance', sync_record.payload->>'datedenaissance', sync_record.payload->>'dateDeNaissance', sync_record.payload->>'date_of_birth', sync_record.payload->>'naissance', sync_record.payload->>'birth', sync_record.payload->>'dob', ''), ''))
from public.app_sync_records sync_record
where sync_record.database_name = 'ProgrammationDB'
  and sync_record.store_name = 'epreuves'
  and sync_record.deleted_at is null
  and nullif(coalesce(sync_record.payload->>'frereId', sync_record.payload->>'proclamateurId', ''), '') is not null
  and nullif(coalesce(sync_record.payload->>'birthdate', sync_record.payload->>'dateNaissance', sync_record.payload->>'date_naissance', sync_record.payload->>'datenaissance', sync_record.payload->>'datedenaissance', sync_record.payload->>'dateDeNaissance', sync_record.payload->>'date_of_birth', sync_record.payload->>'naissance', sync_record.payload->>'dateOfBirth', sync_record.payload->>'birth', sync_record.payload->>'dob', ''), '') is not null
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

  if caller_role in ('owner', 'coordinateur', 'secretaire', 'responsable_predication')
    or caller_has_all_reports then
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
    public.can_access_sync_store(assembly_id, store_name)
    and (store_name <> 'proclamateurs' or public.can_edit_proclamateurs(assembly_id))
    and (
      store_name <> 'detailPredication'
      or public.can_access_report_sync_record(assembly_id, record_id, payload, 'update')
    )
  );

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
  select
    target_field = 'birthdate'
    and (
      exists (
        select 1
        from public.assembly_memberships membership
        where membership.assembly_id = target_assembly_id
          and membership.user_id = auth.uid()
          and membership.proclamateur_id = target_proclamateur_id
      )
      or exists (
        select 1
        from public.assembly_memberships membership
        where membership.assembly_id = target_assembly_id
          and membership.user_id = auth.uid()
          and membership.role in ('owner', 'coordinateur')
      )
      or exists (
        select 1
        from public.assembly_memberships membership
        join public.app_sync_records caller_record
          on caller_record.assembly_id = membership.assembly_id
          and caller_record.database_name = 'ProclamateursDB'
          and caller_record.store_name = 'proclamateurs'
          and caller_record.record_id = membership.proclamateur_id
          and caller_record.deleted_at is null
        join public.app_sync_records leader_record
          on leader_record.assembly_id = membership.assembly_id
          and leader_record.database_name = 'ProclamateursDB'
          and leader_record.store_name = 'groupLeaders'
          and leader_record.deleted_at is null
          and membership.proclamateur_id in (
            leader_record.payload->>'leaderId',
            leader_record.payload->>'adjointId'
          )
        join public.app_sync_records target_record
          on target_record.assembly_id = membership.assembly_id
          and target_record.database_name = 'ProclamateursDB'
          and target_record.store_name = 'proclamateurs'
          and target_record.record_id = target_proclamateur_id
          and target_record.deleted_at is null
        where membership.assembly_id = target_assembly_id
          and membership.user_id = auth.uid()
          and (
            membership.role = 'ancien'
            or exists (
              select 1 from public.assembly_page_permissions elder_permission
              where elder_permission.assembly_id = target_assembly_id
                and elder_permission.user_id = auth.uid()
                and elder_permission.page_key = 'proclamateurs:elder'
            )
            or lower(trim(coalesce(caller_record.payload->>'service', '')))
              in ('ancien', 'ancien pp')
          )
          and nullif(trim(leader_record.payload->>'group'), '') is not null
          and lower(trim(leader_record.payload->>'group'))
            = lower(trim(target_record.payload->>'groupe'))
      )
    )
    or (
      target_field = 'emergency'
      and exists (
        select 1
        from public.assembly_memberships membership
        where membership.assembly_id = target_assembly_id
          and membership.user_id = auth.uid()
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
      and permission.page_key in ('proclamateurs:contact', 'proclamateurs:elder')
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
  if target_decision is null or target_decision not in ('approve', 'reject') then
    raise exception 'Décision invalide';
  end if;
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
  select role into caller_role
  from public.assembly_memberships
  where assembly_id = target_assembly_id and user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner', 'coordinateur', 'secretaire') then
    raise exception 'Accès administrateur requis';
  end if;

  select jsonb_build_object(
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', request.user_id,
      'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'status', request.status,
      'created_at', request.created_at
    ) order by request.created_at desc)
    from public.assembly_access_requests request
    join auth.users account on account.id = request.user_id
    where request.assembly_id = target_assembly_id and request.status = 'pending'), '[]'::jsonb),
    'contact_requests', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', request.user_id,
      'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'created_at', request.created_at
    ) order by request.created_at)
    from public.assembly_emergency_contact_requests request
    join auth.users account on account.id = request.user_id
    where request.assembly_id = target_assembly_id and request.status = 'pending'), '[]'::jsonb),
    'users', coalesce((select jsonb_agg(jsonb_build_object(
      'user_id', membership.user_id,
      'email', lower(coalesce(account.email, '')),
      'name', trim(coalesce(account.raw_user_meta_data->>'prenom', '') || ' ' || coalesce(account.raw_user_meta_data->>'nom', '')),
      'role', membership.role,
      'proclamateur_id', membership.proclamateur_id,
      'pages', coalesce((select jsonb_agg(permission.page_key order by permission.page_key)
        from public.assembly_page_permissions permission
        where permission.assembly_id = target_assembly_id and permission.user_id = membership.user_id), '[]'::jsonb)
    ) order by account.email)
    from public.assembly_memberships membership
    join auth.users account on account.id = membership.user_id
    where membership.assembly_id = target_assembly_id), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.list_assembly_access(text) from public;
grant execute on function public.list_assembly_access(text) to authenticated;

create or replace function public.mark_emergency_contact_request_approved()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.page_key = 'proclamateurs:contact' then
    update public.assembly_emergency_contact_requests
    set status = 'approved', updated_at = now()
    where assembly_id = new.assembly_id and user_id = new.user_id and status = 'pending';
  end if;
  return new;
end;
$$;

drop trigger if exists mark_emergency_contact_request_approved on public.assembly_page_permissions;
create trigger mark_emergency_contact_request_approved
  after insert on public.assembly_page_permissions
  for each row execute function public.mark_emergency_contact_request_approved();

create or replace function public.cleanup_member_private_data()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.database_name = 'ProclamateursDB'
    and new.store_name = 'proclamateurs'
    and new.deleted_at is not null then
    delete from public.assembly_member_private_data
    where assembly_id = new.assembly_id and proclamateur_id = new.record_id;
    delete from public.assembly_emergency_contact_requests request
    using public.assembly_memberships membership
    where membership.assembly_id = new.assembly_id
      and membership.proclamateur_id = new.record_id
      and request.assembly_id = membership.assembly_id
      and request.user_id = membership.user_id;
  end if;
  return new;
end;
$$;

drop trigger if exists cleanup_member_private_data on public.app_sync_records;
create trigger cleanup_member_private_data
  after insert or update on public.app_sync_records
  for each row execute function public.cleanup_member_private_data();

select public.parse_member_birthdate('07-nov.-2006');

notify pgrst, 'reload schema';
commit;
