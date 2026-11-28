begin;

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
          select 1
          from public.assembly_memberships membership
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

commit;
