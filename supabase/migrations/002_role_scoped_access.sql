-- Evermore Education: role-scoped staff permissions
-- Apply AFTER supabase/schema.sql in the Supabase SQL Editor.
-- This migration narrows the initial "all staff" policies so lecturers only
-- manage courses to which an administrator has explicitly assigned them.

create table if not exists public.course_staff (
  course_id uuid not null references public.courses(id) on delete cascade,
  lecturer_id uuid not null references public.profiles(id) on delete cascade,
  assigned_at timestamptz not null default now(),
  primary key (course_id, lecturer_id)
);

alter table public.course_staff enable row level security;

create or replace function public.is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin'
  );
$$;

create or replace function public.can_manage_course(target_course_id uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin() or exists (
    select 1 from public.course_staff cs
    join public.profiles p on p.id = cs.lecturer_id
    where cs.course_id = target_course_id
      and cs.lecturer_id = auth.uid()
      and p.role = 'lecturer'
  );
$$;

-- Only administrators can assign lecturers or change institutional roles.
create policy "admins manage course staff"
on public.course_staff for all
using (public.is_admin())
with check (public.is_admin());

create policy "lecturers read own course assignments"
on public.course_staff for select
using (lecturer_id = auth.uid());

create policy "admins update profiles"
on public.profiles for update
using (public.is_admin())
with check (public.is_admin());

-- Replace broad staff course access with administrator / assigned lecturer access.
drop policy if exists "staff manage courses" on public.courses;
create policy "admins manage courses"
on public.courses for all
using (public.is_admin())
with check (public.is_admin());

create policy "assigned lecturers update courses"
on public.courses for update
using (public.can_manage_course(id))
with check (public.can_manage_course(id));

-- Course structure is editable only by an administrator or assigned lecturer.
create policy "staff manage modules"
on public.modules for all
using (public.can_manage_course(course_id))
with check (public.can_manage_course(course_id));

create policy "staff manage lessons"
on public.lessons for all
using (
  exists (
    select 1 from public.modules m
    where m.id = module_id and public.can_manage_course(m.course_id)
  )
)
with check (
  exists (
    select 1 from public.modules m
    where m.id = module_id and public.can_manage_course(m.course_id)
  )
);

-- Assignment creation and editing is restricted to the course's staff.
create policy "staff manage assignments"
on public.assignments for all
using (public.can_manage_course(course_id))
with check (public.can_manage_course(course_id));

-- A lecturer may see and grade submissions only for assigned courses.
drop policy if exists "student reads own submissions" on public.submissions;
create policy "students and assigned staff read submissions"
on public.submissions for select
using (
  student_id = auth.uid()
  or exists (
    select 1 from public.assignments a
    where a.id = assignment_id and public.can_manage_course(a.course_id)
  )
);

drop policy if exists "staff grades submissions" on public.submissions;
create policy "assigned staff grade submissions"
on public.submissions for update
using (
  exists (
    select 1 from public.assignments a
    where a.id = assignment_id and public.can_manage_course(a.course_id)
  )
)
with check (
  exists (
    select 1 from public.assignments a
    where a.id = assignment_id and public.can_manage_course(a.course_id)
  )
);

-- Only administrators publish institutional timetable entries and announcements.
drop policy if exists "staff manage timetable" on public.timetable_sessions;
create policy "admins manage timetable"
on public.timetable_sessions for all
using (public.is_admin())
with check (public.is_admin());

drop policy if exists "staff manage announcements" on public.announcements;
create policy "admins manage announcements"
on public.announcements for all
using (public.is_admin())
with check (public.is_admin());

-- Only administrators issue institutional certificates.
drop policy if exists "staff issue certificates" on public.certificates;
create policy "admins issue certificates"
on public.certificates for insert
with check (public.is_admin());

-- Keep the original public.is_staff() helper for existing read policies.
-- It is intentionally not used for privileged write access in this migration.

-- Narrow staff access to learner records: administrators see institution-wide
-- records; lecturers see progress only for their assigned course(s).
drop policy if exists "profiles read own or staff" on public.profiles;
create policy "profiles read own admin or assigned lecturer"
on public.profiles for select
using (
  id = auth.uid()
  or public.is_admin()
  or exists (
    select 1
    from public.enrollments e
    join public.course_staff cs on cs.course_id = e.course_id
    where e.student_id = profiles.id
      and cs.lecturer_id = auth.uid()
  )
);

drop policy if exists "staff manages progress" on public.lesson_progress;
create policy "assigned staff update course progress"
on public.lesson_progress for update
using (
  exists (
    select 1
    from public.lessons l
    join public.modules m on m.id = l.module_id
    where l.id = lesson_id and public.can_manage_course(m.course_id)
  )
)
with check (
  exists (
    select 1
    from public.lessons l
    join public.modules m on m.id = l.module_id
    where l.id = lesson_id and public.can_manage_course(m.course_id)
  )
);

drop policy if exists "student reads own quiz attempts" on public.quiz_attempts;
create policy "students and admins read quiz attempts"
on public.quiz_attempts for select
using (student_id = auth.uid() or public.is_admin());

drop policy if exists "student certificates own" on public.certificates;
create policy "students and admins read certificates"
on public.certificates for select
using (student_id = auth.uid() or public.is_admin());

-- Students can only enrol in published courses; assigned lecturers see only
-- enrolments for their courses.
drop policy if exists "student reads own enrolments" on public.enrollments;
create policy "students and assigned staff read enrolments"
on public.enrollments for select
using (
  student_id = auth.uid()
  or public.is_admin()
  or public.can_manage_course(course_id)
);

drop policy if exists "student enrols self" on public.enrollments;
create policy "students enrol in published courses"
on public.enrollments for insert
with check (
  student_id = auth.uid()
  and exists (
    select 1 from public.courses c
    where c.id = course_id and c.published = true
  )
);

-- Progress and assessment writes must relate to a course the learner is
-- actually enrolled in, rather than any arbitrary lesson or assignment.
drop policy if exists "student records own progress" on public.lesson_progress;
create policy "enrolled students record own progress"
on public.lesson_progress for insert
with check (
  student_id = auth.uid()
  and exists (
    select 1
    from public.lessons l
    join public.modules m on m.id = l.module_id
    join public.enrollments e on e.course_id = m.course_id
    where l.id = lesson_id and e.student_id = auth.uid()
  )
);

drop policy if exists "student submits own work" on public.submissions;
create policy "enrolled students submit published assignments"
on public.submissions for insert
with check (
  student_id = auth.uid()
  and status in ('draft','submitted')
  and grade is null
  and feedback is null
  and exists (
    select 1
    from public.assignments a
    join public.enrollments e on e.course_id = a.course_id
    where a.id = assignment_id
      and a.published = true
      and e.student_id = auth.uid()
  )
);

drop policy if exists "student creates own quiz attempts" on public.quiz_attempts;
create policy "enrolled students create quiz attempts"
on public.quiz_attempts for insert
with check (
  student_id = auth.uid()
  and exists (
    select 1
    from public.courses c
    join public.enrollments e on e.course_id = c.id
    where c.slug = course_slug and c.published = true
      and e.student_id = auth.uid()
  )
);

-- Staff visibility follows the same role scope as write access.
drop policy if exists "published courses readable" on public.courses;
create policy "published courses or assigned staff readable"
on public.courses for select
using (published or public.can_manage_course(id));

drop policy if exists "published modules readable" on public.modules;
create policy "published modules or assigned staff readable"
on public.modules for select
using (
  exists (
    select 1 from public.courses c
    where c.id = course_id and (c.published or public.can_manage_course(c.id))
  )
);

drop policy if exists "published lessons readable" on public.lessons;
create policy "published lessons or assigned staff readable"
on public.lessons for select
using (
  exists (
    select 1 from public.modules m
    join public.courses c on c.id = m.course_id
    where m.id = module_id and (c.published or public.can_manage_course(c.id))
  )
);

drop policy if exists "published assignments readable" on public.assignments;
create policy "published assignments or assigned staff readable"
on public.assignments for select
using (published or public.can_manage_course(course_id));

-- Permit learners to update their own existing progress row (for idempotent
-- upserts) without granting them access to another learner's record.
create policy "enrolled students update own progress"
on public.lesson_progress for update
using (
  student_id = auth.uid()
  and exists (
    select 1
    from public.lessons l
    join public.modules m on m.id = l.module_id
    join public.enrollments e on e.course_id = m.course_id
    where l.id = lesson_id and e.student_id = auth.uid()
  )
)
with check (
  student_id = auth.uid()
  and exists (
    select 1
    from public.lessons l
    join public.modules m on m.id = l.module_id
    join public.enrollments e on e.course_id = m.course_id
    where l.id = lesson_id and e.student_id = auth.uid()
  )
);

-- Learners may revise their own work, but cannot set grades or lecturer feedback.
create policy "students revise own ungraded submissions"
on public.submissions for update
using (
  student_id = auth.uid()
  and status in ('draft','submitted')
  and grade is null
)
with check (
  student_id = auth.uid()
  and status in ('draft','submitted')
  and grade is null
  and feedback is null
  and exists (
    select 1
    from public.assignments a
    join public.enrollments e on e.course_id = a.course_id
    where a.id = assignment_id
      and e.student_id = auth.uid()
  )
);

-- Supabase's Data API exposure is opt-in for newly created public tables.
-- Explicit grants expose only the required operations; RLS still controls rows.
grant select on public.faculties, public.courses, public.modules, public.lessons,
  public.assignments, public.timetable_sessions, public.announcements
to anon, authenticated;

grant select, insert, update on public.profiles to authenticated;
grant select, insert on public.enrollments to authenticated;
grant select, insert, update on public.lesson_progress to authenticated;
grant select, insert, update on public.submissions to authenticated;
grant select, insert on public.quiz_attempts to authenticated;
grant select on public.certificates to authenticated;
grant insert on public.certificates to authenticated;
grant select, insert, update, delete on public.course_staff to authenticated;

-- Privileged table operations remain protected by the RLS policies above.
grant insert, update, delete on public.courses, public.modules, public.lessons,
  public.assignments, public.timetable_sessions, public.announcements
to authenticated;
