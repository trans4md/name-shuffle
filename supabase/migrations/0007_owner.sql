-- Owner: a privilege level above Admin. Owners can do everything Admins can, and only Owners can
-- change levels or edit, set passwords for, or remove Admin and Owner accounts (enforced in admin-users).
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles add constraint profiles_role_check check (role in ('User', 'Admin', 'Owner'));

-- Admin screens and data are for Admins and Owners.
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('Admin', 'Owner'));
$$;

-- The first Owner.
update public.profiles set role = 'Owner' where username = 'trans4md';
