# School Management System

A Rails 8 modular monolith for running a school. The initial domain covers academic calendars, classrooms, students and guardians, staff, enrollment, subjects, attendance, assessments, and grades.

## Stack

- Ruby 3.4 and Rails 8
- MySQL 8 using `mysql2` and full `utf8mb4` support
- Server-rendered ERB with Turbo and Stimulus
- Tailwind CSS
- Solid Queue, Solid Cache, and Solid Cable

## Setup

Prerequisites: Ruby 3.4+, MySQL 8+, and a working C compiler/MySQL client library for `mysql2`.

```sh
bundle install
DB_USERNAME=root DB_PASSWORD=your_password bin/rails db:prepare
DB_USERNAME=root DB_PASSWORD=your_password bin/rails db:seed
bin/dev
```

Database settings can be supplied with `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD`, and `DB_NAME`.

Demo seed accounts use school code `DEMO`. The administrator is `admin@example.test` / `ChangeMe123!`. Teacher accounts use the emails in `db/seeds/demo_school.rb` and password `Teacher123!`. Override these defaults with `ADMIN_PASSWORD` and `TEACHER_PASSWORD` when seeding.

Parent portal: `parent1@example.test` / `Parent123!`. Student portal: `student@example.test` / `Student123!`. Override with `PARENT_PASSWORD` and `STUDENT_PASSWORD` when seeding.

## Included modules

Role-scoped portals, admissions and promotion, bulk attendance, configurable assessments, approval and publishing, bulk result entry, report cards, lesson notes, timetable, announcements, billing and payments, student documents, and audit history.

See [docs/architecture.md](docs/architecture.md) for the frontend decision and schema explanation.

## Import students by class

As an administrator, open **Students → Upload students by class**. Download the
CSV template, fill one row per student, select the destination class and academic
year, then upload a UTF-8 CSV (maximum 2 MB).

The required headers are `first_name` and `last_name`; new students need both
values. Supply `class` or `grade`, or choose a default class. Other supported
columns are `admission_number`, `date_of_birth`, `gender`, `admitted_on`, `status`,
`medical_notes`, and `enrolled_on`. Dates use `YYYY-MM-DD`; gender accepts
`female`, `male`, `non_binary`, or `undisclosed`.

Leave `admission_number` blank or omit the column for new students. The system
assigns a unique number such as `STU-8F43A920D7C61B05` during the upload. Export
students afterward to obtain those numbers, and include them in future uploads
to update existing records. Uploading rows without admission numbers again
creates new students; names are not used to guess identity. Keep supplied
admission numbers as text to retain leading zeros.

The import matches supplied admission numbers within the signed-in school and
creates missing class enrollments. Blank optional fields preserve existing
values. New students default to active, undisclosed gender and today's admission
date; enrollment date defaults to admission date. Any invalid row cancels the
entire upload and reports the row number. Transfers to another class in the same
academic year must be handled separately.

The student CSV template also accepts `grade`, using the school's grade-level
name (for example `Grade 4`). A grade with one class in the selected academic
year selects that class automatically. For multiple sections, supply `class`
(for example `Grade 4A`) or select a default class in that grade. If both columns
are supplied they must agree. Student exports include `class` and `grade` from
the current academic year's active enrollment.
