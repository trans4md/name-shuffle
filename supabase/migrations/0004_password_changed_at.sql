-- Record when each member's password was last changed.
alter table public.profiles add column password_changed_at timestamptz;

-- Set by the database whenever a password actually changes in Supabase Auth,
-- whether the member changed it or an Admin set it.
create or replace function public.on_auth_password_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password then
    update public.profiles set password_changed_at = now() where id = new.id;
  end if;
  return new;
end $$;
revoke all on function public.on_auth_password_change() from public, anon, authenticated;

drop trigger if exists on_auth_password_change on auth.users;
create trigger on_auth_password_change
  after update of encrypted_password on auth.users
  for each row execute function public.on_auth_password_change();
