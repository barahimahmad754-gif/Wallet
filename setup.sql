-- ═══════════════════════════════════════════════════════════
--  إعداد قاعدة بيانات برنامج العمرة (Supabase)
--  الصق الملف كامل في: SQL Editor ← New query ← Run
--  قبل التشغيل: غيّر الإيميل في السطر المعلَّم ↓ إلى إيميلك أنت
-- ═══════════════════════════════════════════════════════════

-- المسجلين
create table if not exists registrations (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  name        text not null check (char_length(name) between 2 and 80),
  national_id text not null unique check (national_id ~ '^[12][0-9]{9}$'),
  gender      text not null check (gender in ('m','f')),
  age         int  not null check (age between 1 and 110),
  phone       text not null unique check (phone ~ '^05[0-9]{8}$'),
  district    text not null check (char_length(district) between 1 and 60),
  last_umrah  text not null check (last_umrah in ('never','6m','1y','2y','5y','5y+')),
  notes       text check (char_length(notes) <= 300)
);

-- إعدادات الموقع (صف واحد فقط)
create table if not exists settings (
  id            int primary key default 1 check (id = 1),
  program_name  text not null default 'برنامج العمرة',
  intro         text not null default 'سجّل بياناتك وبنتواصل معك إن شاء الله.',
  districts     text[] not null default array['الدار البيضاء','العزيزية'],
  is_open       boolean not null default true
);
insert into settings (id) values (1) on conflict do nothing;

-- المشرفين (اللي يقدرون يشوفون القائمة)
create table if not exists admins (email text primary key);
insert into admins (email) values ('ضع_ايميلك_هنا@gmail.com')   -- ← غيّر هذا
on conflict do nothing;

create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from admins where email = auth.jwt() ->> 'email');
$$;

-- الصلاحيات: أي أحد يسجّل، والمشرف بس يقرأ ويعدّل ويحذف
alter table registrations enable row level security;
alter table settings      enable row level security;
alter table admins        enable row level security;

drop policy if exists "anyone can register" on registrations;
create policy "anyone can register" on registrations
  for insert to anon, authenticated
  with check ((select is_open from settings where id = 1));

drop policy if exists "admin reads" on registrations;
create policy "admin reads" on registrations for select to authenticated using (is_admin());
drop policy if exists "admin edits" on registrations;
create policy "admin edits" on registrations for update to authenticated using (is_admin());
drop policy if exists "admin deletes" on registrations;
create policy "admin deletes" on registrations for delete to authenticated using (is_admin());

drop policy if exists "anyone reads settings" on settings;
create policy "anyone reads settings" on settings for select using (true);
drop policy if exists "admin edits settings" on settings;
create policy "admin edits settings" on settings for update to authenticated using (is_admin());

-- تحديث القائمة مباشرة عند أي تسجيل جديد
do $$ begin
  alter publication supabase_realtime add table registrations;
exception when others then null; end $$;
