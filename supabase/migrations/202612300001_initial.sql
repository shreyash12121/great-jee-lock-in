-- The Great JEE Lock In: run in Supabase SQL Editor as project owner.
create extension if not exists pgcrypto;
create type public.exam_type as enum ('JEE','NEET');
create table public.roster (
  id uuid primary key default gen_random_uuid(), name text not null unique,
  exam_type public.exam_type not null, claimed_by uuid unique references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
insert into public.roster(name,exam_type) values
('Shreyash','JEE'),('Jothish','JEE'),('Aarush','JEE'),('Advik','JEE'),('Aditya','JEE'),('Ishaan','JEE'),('Vivaan','NEET'),('Vijval','JEE'),('Utkarsh','NEET'),('Adith','JEE'),('Ihaan','JEE'),('Abhinav','JEE'),('Pranav','JEE'),('Ashish','JEE'),('Triankush','JEE'),('Aryan','JEE');
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  roster_id uuid not null unique references public.roster(id),
  display_name text not null, exam_type public.exam_type not null,
  email text not null, is_admin boolean not null default false,
  created_at timestamptz not null default now()
);
create table public.daily_entries (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
  entry_date date not null default current_date,
  study_hours numeric(4,2) not null default 0 check(study_hours between 0 and 24),
  physics_questions integer not null default 0 check(physics_questions >= 0),
  chemistry_questions integer not null default 0 check(chemistry_questions >= 0),
  maths_questions integer check(maths_questions is null or maths_questions >= 0),
  biology_questions integer check(biology_questions is null or biology_questions >= 0),
  notes text check(notes is null or char_length(notes) <= 2000),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(user_id,entry_date),
  check ((maths_questions is null and biology_questions is not null) or (maths_questions is not null and biology_questions is null))
);
create table public.app_settings(key text primary key, value jsonb not null);
insert into public.app_settings values ('score_per_hour','10'::jsonb) on conflict do nothing;

create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from profiles where id=auth.uid() and is_admin) $$;
revoke all on function public.is_admin() from public; grant execute on function public.is_admin() to authenticated;

-- Admin-only account linking. The caller supplies an authenticated user's UUID and an unclaimed roster name.
create or replace function public.admin_link_member(target_user uuid, member_name text) returns void
language plpgsql security definer set search_path=public,auth as $$
declare r public.roster%rowtype; u auth.users%rowtype;
begin
 if not public.is_admin() then raise exception 'Administrator access required'; end if;
 select * into u from auth.users where id=target_user;
 if u.id is null then raise exception 'Authenticated account not found'; end if;
 select * into r from public.roster where name=member_name for update;
 if r.id is null then raise exception 'Roster member not found'; end if;
 if r.claimed_by is not null then raise exception 'Roster member already linked'; end if;
 if exists(select 1 from profiles where id=target_user) then raise exception 'Account already linked'; end if;
 update roster set claimed_by=target_user where id=r.id;
 insert into profiles(id,roster_id,display_name,exam_type,email) values(target_user,r.id,r.name,r.exam_type,coalesce(u.email,''));
end $$;
revoke all on function public.admin_link_member(uuid,text) from public; grant execute on function public.admin_link_member(uuid,text) to authenticated;

create or replace function public.admin_accounts() returns table(user_id uuid,email text,created_at timestamptz,member_name text,exam public.exam_type,linked boolean)
language plpgsql security definer set search_path=public,auth as $$ begin
 if not public.is_admin() then raise exception 'Administrator access required'; end if;
 return query select u.id,u.email,u.created_at,r.name,r.exam_type,(p.id is not null) from auth.users u left join profiles p on p.id=u.id left join roster r on r.id=p.roster_id order by u.created_at desc;
end $$;
revoke all on function public.admin_accounts() from public; grant execute on function public.admin_accounts() to authenticated;

create or replace function public.admin_set_score_multiplier(mult numeric) returns void language plpgsql security definer set search_path=public as $$ begin
 if not public.is_admin() then raise exception 'Administrator access required'; end if;
 if mult < 0 or mult > 1000 then raise exception 'Multiplier must be between 0 and 1000'; end if;
 insert into app_settings(key,value) values('score_per_hour',to_jsonb(mult)) on conflict(key) do update set value=excluded.value;
end $$;
revoke all on function public.admin_set_score_multiplier(numeric) from public; grant execute on function public.admin_set_score_multiplier(numeric) to authenticated;

create or replace function public.get_score_multiplier() returns numeric language sql stable security definer set search_path=public as $$ select coalesce((select (value #>> '{}')::numeric from app_settings where key='score_per_hour'),10) $$;
grant execute on function public.get_score_multiplier() to authenticated;

create or replace function public.set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at=now(); return new; end $$;
create trigger daily_entries_updated before update on public.daily_entries for each row execute function public.set_updated_at();

alter table public.roster enable row level security; alter table public.profiles enable row level security; alter table public.daily_entries enable row level security; alter table public.app_settings enable row level security;
create policy "authenticated squad can read roster" on public.roster for select to authenticated using (exists(select 1 from profiles where id=auth.uid()));
create policy "squad can read profiles" on public.profiles for select to authenticated using (exists(select 1 from profiles where id=auth.uid()));
create policy "squad can read entries" on public.daily_entries for select to authenticated using (exists(select 1 from profiles where id=auth.uid()));
create policy "owner inserts own entry" on public.daily_entries for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from profiles p where p.id=auth.uid() and ((p.exam_type='JEE' and maths_questions is not null and biology_questions is null) or (p.exam_type='NEET' and biology_questions is not null and maths_questions is null))));
create policy "owner updates own entry" on public.daily_entries for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid() and exists(select 1 from profiles p where p.id=auth.uid() and ((p.exam_type='JEE' and maths_questions is not null and biology_questions is null) or (p.exam_type='NEET' and biology_questions is not null and maths_questions is null))));
create policy "owner deletes own entry" on public.daily_entries for delete to authenticated using(user_id=auth.uid());
create policy "squad reads score setting" on public.app_settings for select to authenticated using(key='score_per_hour');

-- Bootstrap admin after first login + roster linking: update the chosen profile in SQL Editor.
-- update public.profiles set is_admin=true where email='YOUR_ADMIN_EMAIL';

-- Enable Supabase Realtime for shared daily-entry updates (safe if already enabled).
do $$ begin
  alter publication supabase_realtime add table public.daily_entries;
exception when duplicate_object then null;
end $$;
