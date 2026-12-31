-- Comptes conducteurs créés par un agent (Edge Function create-driver) :
-- le conducteur reçoit un mot de passe temporaire et doit le changer
-- à sa première connexion.
alter table public.profiles
  add column must_change_password boolean not null default false;

-- L'obligation est levée par la base dès que le mot de passe change
-- réellement : le client ne peut pas la lever lui-même, car il n'a
-- aucun droit de modification sur public.profiles.
create function private.clear_password_flag()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password then
    update public.profiles
      set must_change_password = false
      where id = new.id and must_change_password;
  end if;
  return new;
end
$$;

revoke all on function private.clear_password_flag() from public;

create trigger on_password_changed
  after update of encrypted_password on auth.users
  for each row execute function private.clear_password_flag();
