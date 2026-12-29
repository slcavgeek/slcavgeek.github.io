-- PLEN database setup
-- Supabase → SQL Editor → New query → paste ALL of this → Run.
-- Run it once. (Running it twice gives "already exists" errors; that's harmless.)

-- ---------- tables ----------
create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  username text unique not null check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text not null default '' check (char_length(display_name) <= 40),
  bio text not null default '' check (char_length(bio) <= 200),
  home_airport text not null default '' check (char_length(home_airport) <= 8),
  avatar_url text not null default '',
  is_admin boolean not null default false,
  banned boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.posts (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  text text not null default '' check (char_length(text) <= 1000),
  image_url text not null default '',
  airport text not null default '' check (char_length(airport) <= 8),
  aircraft text not null default '' check (char_length(aircraft) <= 60),
  airline text not null default '' check (char_length(airline) <= 60),
  reg text not null default '' check (char_length(reg) <= 12),
  created_at timestamptz not null default now(),
  check (text <> '' or image_url <> '')
);
create index on public.posts (created_at desc);
create index on public.posts (airport);
create index on public.posts (user_id);

create table public.likes (
  post_id bigint references public.posts on delete cascade,
  user_id uuid default auth.uid() references public.profiles on delete cascade,
  primary key (post_id, user_id)
);

create table public.comments (
  id bigint generated always as identity primary key,
  post_id bigint not null references public.posts on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  created_at timestamptz not null default now()
);
create index on public.comments (post_id);

create table public.follows (
  follower uuid default auth.uid() references public.profiles on delete cascade,
  following uuid references public.profiles on delete cascade,
  primary key (follower, following),
  check (follower <> following)
);

create table public.reports (
  id bigint generated always as identity primary key,
  post_id bigint references public.posts on delete cascade,
  reporter uuid not null default auth.uid() references public.profiles on delete cascade,
  reason text not null default '' check (char_length(reason) <= 300),
  created_at timestamptz not null default now()
);

-- ---------- helpers ----------
create function public.is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from profiles where id = auth.uid()), false)
$$;
create function public.can_post() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select not banned from profiles where id = auth.uid()), false)
$$;
create function public.set_ban(uid uuid, b boolean) returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'Admins only'; end if;
  update profiles set banned = b where id = uid;
end $$;

-- every new account gets a profile automatically
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, username, display_name)
  values (new.id, lower(new.raw_user_meta_data->>'username'), coalesce(new.raw_user_meta_data->>'username', ''));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- security rules (who can do what) ----------
alter table public.profiles enable row level security;
alter table public.posts    enable row level security;
alter table public.likes    enable row level security;
alter table public.comments enable row level security;
alter table public.follows  enable row level security;
alter table public.reports  enable row level security;

create policy "anyone reads profiles" on public.profiles for select using (true);
create policy "edit own profile" on public.profiles for update using (auth.uid() = id) with check (auth.uid() = id);
-- people can only change these columns (not is_admin / banned / username)
revoke update on public.profiles from anon, authenticated;
grant update (display_name, bio, home_airport, avatar_url) on public.profiles to authenticated;

create policy "anyone reads posts" on public.posts for select using (true);
create policy "post as yourself" on public.posts for insert to authenticated with check (auth.uid() = user_id and public.can_post());
create policy "delete own post or admin" on public.posts for delete to authenticated using (auth.uid() = user_id or public.is_admin());

create policy "anyone reads likes" on public.likes for select using (true);
create policy "like as yourself" on public.likes for insert to authenticated with check (auth.uid() = user_id and public.can_post());
create policy "unlike own" on public.likes for delete to authenticated using (auth.uid() = user_id);

create policy "anyone reads comments" on public.comments for select using (true);
create policy "comment as yourself" on public.comments for insert to authenticated with check (auth.uid() = user_id and public.can_post());
create policy "delete own comment or admin" on public.comments for delete to authenticated using (auth.uid() = user_id or public.is_admin());

create policy "anyone reads follows" on public.follows for select using (true);
create policy "follow as yourself" on public.follows for insert to authenticated with check (auth.uid() = follower);
create policy "unfollow own" on public.follows for delete to authenticated using (auth.uid() = follower);

create policy "report as yourself" on public.reports for insert to authenticated with check (auth.uid() = reporter);
create policy "admins read reports" on public.reports for select to authenticated using (public.is_admin());
create policy "admins clear reports" on public.reports for delete to authenticated using (public.is_admin());

-- ---------- photo storage ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('plen', 'plen', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy "plen upload to own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'plen' and (storage.foldername(name))[1] = auth.uid()::text and public.can_post());
create policy "plen delete own or admin" on storage.objects for delete to authenticated
  using (bucket_id = 'plen' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ---------- AFTER you make your own account on Plen, run this ONE line (change the username) ----------
-- update public.profiles set is_admin = true where username = 'slcaviation';
