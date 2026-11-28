-- Migration pour les demandes de réinitialisation approuvées.
-- Requiert le schéma principal (assembly_memberships et app_sync_records).
-- Ce script crée les objets de base de données, mais ne déploie pas les Edge Functions
-- et n'active pas le hook Auth Send Email.

begin;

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
set search_path = ''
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
set search_path = ''
as $$
declare
  request_id uuid;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  update public.assembly_password_reset_requests as password_request
  set status = 'sending',
      updated_at = now()
  where password_request.id = (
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
  returning password_request.id into request_id;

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
set search_path = ''
as $$
begin
  if auth.role() is distinct from 'service_role' then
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

notify pgrst, 'reload schema';
commit;
