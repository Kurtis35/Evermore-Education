-- Evermore Education: initial secure academic data foundation
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role text not null default 'student' check (role in ('student','admin','lecturer')),
  created_at timestamptz not null default now()
);
create table if not exists public.faculties (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  description text not null default '',
  created_at timestamptz not null default now()
);
create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  faculty_id uuid references public.faculties(id) on delete set null,
  slug text unique not null,
  title text not null,
  description text not null default '',
  level text not null default 'Foundation',
  estimated_hours integer not null default 8,
  published boolean not null default false,
  created_at timestamptz not null default now()
);
create table if not exists public.modules (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  position integer not null default 1,
  unique(course_id, position)
);
create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  module_id uuid not null references public.modules(id) on delete cascade,
  title text not null,
  content text not null default '',
  position integer not null default 1,
  estimated_minutes integer not null default 20,
  unique(module_id, position)
);
create table if not exists public.enrollments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  enrolled_at timestamptz not null default now(),
  unique(student_id, course_id)
);
create table if not exists public.lesson_progress (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  completed_at timestamptz not null default now(),
  unique(student_id, lesson_id)
);
create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  instructions text not null default '',
  due_at timestamptz,
  published boolean not null default false
);
create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  response text not null default '',
  status text not null default 'submitted' check (status in ('draft','submitted','graded')),
  grade numeric(5,2) check (grade between 0 and 100),
  feedback text,
  submitted_at timestamptz not null default now(),
  unique(assignment_id, student_id)
);
create table if not exists public.quiz_attempts (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_slug text not null,
  score numeric(5,2) not null check (score between 0 and 100),
  answers jsonb not null default '{}'::jsonb,
  completed_at timestamptz not null default now()
);
create table if not exists public.timetable_sessions (
  id uuid primary key default gen_random_uuid(),
  weekday smallint not null check (weekday between 1 and 7),
  period smallint not null check (period between 1 and 8),
  course_id uuid references public.courses(id) on delete set null,
  title text not null,
  description text not null default '',
  starts_at time not null,
  ends_at time not null,
  instructor text not null default 'Evermore Faculty',
  published boolean not null default false,
  unique(weekday, period)
);
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  published boolean not null default false,
  created_at timestamptz not null default now()
);
create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  certificate_code text unique not null default encode(gen_random_bytes(8),'hex'),
  issued_at timestamptz not null default now(),
  unique(student_id, course_id)
);

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.profiles where id = auth.uid() and role in ('admin','lecturer')) $$;

alter table public.profiles enable row level security;
alter table public.faculties enable row level security;
alter table public.courses enable row level security;
alter table public.modules enable row level security;
alter table public.lessons enable row level security;
alter table public.enrollments enable row level security;
alter table public.lesson_progress enable row level security;
alter table public.assignments enable row level security;
alter table public.submissions enable row level security;
alter table public.quiz_attempts enable row level security;
alter table public.timetable_sessions enable row level security;
alter table public.announcements enable row level security;
alter table public.certificates enable row level security;

create policy "profiles read own or staff" on public.profiles for select using (id = auth.uid() or public.is_staff());
create policy "profile create self" on public.profiles for insert with check (id = auth.uid() and role = 'student');
create policy "profile update self" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid() and role = 'student');
create policy "public read faculties" on public.faculties for select using (true);
create policy "published courses readable" on public.courses for select using (published or public.is_staff());
create policy "staff manage courses" on public.courses for all using (public.is_staff()) with check (public.is_staff());
create policy "published modules readable" on public.modules for select using (exists(select 1 from public.courses c where c.id=course_id and c.published) or public.is_staff());
create policy "published lessons readable" on public.lessons for select using (exists(select 1 from public.modules m join public.courses c on c.id=m.course_id where m.id=module_id and c.published) or public.is_staff());
create policy "student reads own enrolments" on public.enrollments for select using (student_id=auth.uid() or public.is_staff());
create policy "student enrols self" on public.enrollments for insert with check (student_id=auth.uid());
create policy "student reads own progress" on public.lesson_progress for select using (student_id=auth.uid() or public.is_staff());
create policy "student records own progress" on public.lesson_progress for insert with check (student_id=auth.uid());
create policy "staff manages progress" on public.lesson_progress for update using (public.is_staff()) with check (public.is_staff());
create policy "published assignments readable" on public.assignments for select using (published or public.is_staff());
create policy "student reads own submissions" on public.submissions for select using (student_id=auth.uid() or public.is_staff());
create policy "student submits own work" on public.submissions for insert with check (student_id=auth.uid());
create policy "staff grades submissions" on public.submissions for update using (public.is_staff()) with check (public.is_staff());
create policy "student reads own quiz attempts" on public.quiz_attempts for select using (student_id=auth.uid() or public.is_staff());
create policy "student creates own quiz attempts" on public.quiz_attempts for insert with check (student_id=auth.uid());
create policy "published timetable readable" on public.timetable_sessions for select using (published or public.is_staff());
create policy "staff manage timetable" on public.timetable_sessions for all using (public.is_staff()) with check (public.is_staff());
create policy "published announcements readable" on public.announcements for select using (published or public.is_staff());
create policy "staff manage announcements" on public.announcements for all using (public.is_staff()) with check (public.is_staff());
create policy "student certificates own" on public.certificates for select using (student_id=auth.uid() or public.is_staff());
create policy "staff issue certificates" on public.certificates for insert with check (public.is_staff());

-- Create a student profile automatically for new auth users.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$ begin
  insert into public.profiles(id, full_name) values(new.id, coalesce(new.raw_user_meta_data->>'full_name',''));
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

-- Seed the eight faculty records. Course content is seeded in the app's original starter catalogue.
insert into public.faculties(slug,name,description) values
('mathematics-sciences','Mathematics & Sciences','The language of nature, evidence and quantitative reasoning.'),
('computer-ai-engineering','Computer Science, AI & Engineering','Build the systems, tools and technologies shaping tomorrow.'),
('economics-finance-business','Economics, Finance & Business','Understand value, markets, organisations and enterprise.'),
('history-geography-geopolitics','History, Geography & Geopolitics','Explore people, places, power and the forces shaping societies.'),
('psychology-philosophy-behaviour','Psychology, Philosophy & Human Behaviour','Understand minds, arguments, decisions and human action.'),
('technology-innovation-entrepreneurship','Technology, Innovation & Entrepreneurship','Turn insight into useful products, ventures and change.'),
('literature-communication-languages','Literature, Communication & Languages','Develop language, expression, interpretation and influence.'),
('leadership-strategy-development','Leadership, Strategy & Personal Development','Build judgement, capability and the ability to lead.')
on conflict(slug) do nothing;
