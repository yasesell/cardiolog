-- CardioLog şeması: hesap, sayaçlar, premium durumu, duyurular, admin yetkisi.
-- Sağlık ölçümleri sunucuya YÜKLENMEZ; yalnızca sayaçlar tutulur.

create table public.admins (email text primary key);
insert into public.admins(email) values ('onurbalci52@gmail.com');
alter table public.admins enable row level security;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins a
                 where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text, full_name text, avatar_url text,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  app_version text, device text,
  measurement_count int not null default 0,
  medication_count int not null default 0,
  profile_count int not null default 1,
  is_premium boolean not null default false,
  premium_until timestamptz,
  purchase_product text,
  purchase_verified boolean not null default false,
  is_banned boolean not null default false,
  fcm_token text,
  note text
);
alter table public.profiles enable row level security;

create policy "own profile read" on public.profiles for select to authenticated using (id = auth.uid());
create policy "admin read all" on public.profiles for select to authenticated using (public.is_admin());
create policy "own profile update" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy "admin update all" on public.profiles for update to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.profiles_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    new.is_banned := old.is_banned;
    new.note := old.note;
    new.purchase_verified := old.purchase_verified;
    new.created_at := old.created_at;
    new.email := old.email;
  end if;
  return new;
end $$;
create trigger profiles_guard_trg before update on public.profiles
  for each row execute function public.profiles_guard();

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, email, full_name, avatar_url)
  values (new.id, new.email, new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'avatar_url')
  on conflict (id) do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.announcements (
  id bigint generated always as identity primary key,
  title text not null,
  body text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by text
);
alter table public.announcements enable row level security;
create policy "read active announcements" on public.announcements for select to authenticated using (active or public.is_admin());
create policy "admin insert announcements" on public.announcements for insert to authenticated with check (public.is_admin());
create policy "admin update announcements" on public.announcements for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admin delete announcements" on public.announcements for delete to authenticated using (public.is_admin());

create or replace function public.admin_overview() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return json_build_object(
    'total_users', (select count(*) from profiles),
    'new_7d',  (select count(*) from profiles where created_at > now() - interval '7 days'),
    'new_30d', (select count(*) from profiles where created_at > now() - interval '30 days'),
    'active_1d',  (select count(*) from profiles where last_seen_at > now() - interval '1 day'),
    'active_7d',  (select count(*) from profiles where last_seen_at > now() - interval '7 days'),
    'active_30d', (select count(*) from profiles where last_seen_at > now() - interval '30 days'),
    'premium', (select count(*) from profiles where is_premium and (premium_until is null or premium_until > now())),
    'premium_verified', (select count(*) from profiles where is_premium and purchase_verified),
    'banned', (select count(*) from profiles where is_banned),
    'measurements', (select coalesce(sum(measurement_count), 0) from profiles),
    'medications', (select coalesce(sum(medication_count), 0) from profiles),
    'signups_by_day', (select coalesce(json_agg(r order by r.d), '[]'::json) from (
        select created_at::date as d, count(*) as c from profiles
        where created_at > now() - interval '30 days' group by 1) r),
    'active_by_day', (select coalesce(json_agg(r order by r.d), '[]'::json) from (
        select last_seen_at::date as d, count(*) as c from profiles
        where last_seen_at > now() - interval '30 days' group by 1) r)
  );
end $$;

revoke all on function public.admin_overview() from public, anon;
grant execute on function public.admin_overview() to authenticated;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.profiles_guard() from public, anon, authenticated;

-- Kullanıcı kendi hesabını silebilir (Play hesap silme politikası). profiles satırı cascade ile silinir.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
