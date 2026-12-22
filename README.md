# Evermore Education

An independent, university-style learning platform. Evermore is **not an accredited university** and does not issue formally recognised qualifications. Certificates are internal certificates of completion.

## Current MVP

- Responsive public landing page and navigation.
- Eight faculties and 24 original starter courses, with three modules and three lesson outlines per course.
- Course catalogue, course detail, lesson reading view and completion tracking.
- Eight-period sample daily timetable and weekly view.
- Interactive multiple-choice knowledge checks with immediate feedback.
- Assignment briefs and a local demonstration submission workflow.
- Rule-based academic advising based on completed lessons and quiz attempts.
- Student account integration through Supabase Auth (requires configuration).
- Browser-only preview mode when Supabase is not configured.
- SQL schema with row-level security policies for private student records.
- GitHub Pages deployment workflow.

## Important operating modes

**Preview mode:** If Supabase is not configured, the platform opens in preview mode. Learning progress, enrolments and assignment drafts are stored in that browser's local storage. This is useful for evaluating the experience but is not secure student account storage, does not sync between devices and must not be used for real student records.

**Connected mode:** Configure Supabase using the steps below. Authentication uses Supabase Auth. Private academic records are protected by Row Level Security. The schema is a foundation; the MVP UI still uses local browser state for some learning interactions. Do not describe those interactions as cloud-synchronised until persistence adapters are connected and verified.

## Run locally

No build step is required. Serve this folder using any static HTTP server, for example:

```bash
python -m http.server 4173
```

Then open http://localhost:4173.

## Supabase setup

1. Create a free Supabase project.
2. In Project Settings → API, copy the Project URL and anon/publishable key.
3. Put those two public values in `config.js` as `supabaseUrl` and `supabaseAnonKey`.
4. Open SQL Editor and run `supabase/schema.sql`.
5. In Authentication settings, configure the site URL and allowed redirect URLs for your deployed domain.
6. Create your first user through the registration form. To grant administrator access, use the SQL editor while signed in as the project owner:
   `update public.profiles set role = 'admin' where id = '<AUTH_USER_UUID>';`
7. Keep email confirmation enabled for a public launch. Never use the service-role key in the browser.

## Deployment

The included GitHub Actions workflow deploys the repository root to GitHub Pages when pushed to `main`. In repository Settings → Pages, select **GitHub Actions** as the build and deployment source if it is not already selected. The first workflow run may require this setting.

After deployment, add the Pages URL to Supabase Authentication → URL Configuration. GitHub Pages is static hosting; the Supabase project provides authentication and database services.

## QA checklist

- Open the site on desktop and mobile widths.
- Browse all eight faculties and the 24-course catalogue.
- Open a course, enter a lesson, complete it and check My Learning.
- Complete a quiz and inspect immediate scoring and explanations.
- Submit a sample assignment in preview mode; it is saved only in that browser.
- Inspect all eight timetable periods and switch to the weekly view.
- Test sign-up and sign-in only after configuring Supabase.
- Confirm Row Level Security using two separate student accounts before storing real student data.

## Additional MVP features (browser preview)

- Practice examination centre with five-question assessments and automatic scoring.
- Consolidated grades view for course progress, quiz scores and practice examinations.
- Curated learning resources directory linking to OpenStax, Khan Academy, MIT OpenCourseWare, PhET, NASA Science, Project Gutenberg and Our World in Data.
- Student profile and learning-goal editor.
- Internal certificate print view when all course lessons are completed and the course quiz score is at least 67%.
- Local administration workspace to add/remove custom courses and save/delete announcements in the current browser.

All additional preview features use browser-local storage. Custom course and announcement changes are not published to other students. The local administration workspace is not access-controlled and must not be used for real student management or public publishing.

## Current limitations

- Preview-mode data is local to one browser and is not an account or secure database.
- The initial schema provides secure data foundations, but full cloud persistence for every student action is not yet wired into this MVP.
- The admin area is a setup/status view, not yet a complete content-management console.
- Written assignments are not yet graded by lecturers; the preview workflow only records a local draft/submission.
- Examinations, certificates, file uploads, video hosting and lecturer scheduling are planned, not represented as complete.
- Sample timetable sessions are illustrative, not live classes.
- Course starter content is original introductory material and learning prompts, not accredited curriculum.

## License

Private project owner-controlled use. Add a formal license before redistributing.
