-- Fill in the OFFICIAL OAUSTECH names yourself, then run in the SQL Editor.
-- Nothing here is real data; replace every <PLACEHOLDER>.

-- 1) Faculties / schools  (kind = 'faculty' or 'school')
-- insert into public.faculties (name, kind) values
--   ('<OFFICIAL FACULTY OR SCHOOL NAME>', 'faculty');

-- 2) Departments (link each to its faculty by name)
-- insert into public.departments (faculty_id, name)
-- select id, '<OFFICIAL DEPARTMENT NAME>'
-- from public.faculties where name = '<OFFICIAL FACULTY OR SCHOOL NAME>';

-- 3) Academic session (format YYYY/YYYY). Only one can be current.
-- insert into public.academic_sessions (name, is_current) values ('<YYYY/YYYY>', true);

-- 4) Make YOURSELF the first super admin (after you have registered in the app)
-- insert into public.user_roles (user_id, role)
-- select id, 'super_admin' from auth.users where email = '<YOUR EMAIL>';
