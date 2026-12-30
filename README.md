# Clock App

A multi-tenant time tracking and workforce scheduling system with a Flutter client and a Flask REST API. Employees clock in and out, admins plan schedules and export timesheets, and the backend works out Swedish unsocial-hours pay (*OB-tillägg*).

I built this in 2025 as a full-stack project. It is not in production use.

![Monthly schedule with OB days marked](docs/screenshots/schedule.png)

| Employee management | Monthly summary with OB hours |
| --- | --- |
| ![Admin page](docs/screenshots/admin.png) | ![Monthly summary](docs/screenshots/summary.png) |

| Clocking in | Sign in |
| --- | --- |
| ![Worker home page with a clock and a Clock In button](docs/screenshots/worker.png) | ![Login page](docs/screenshots/login.png) |

## Features

**Workers**
- Clock in and out, and edit registered work times
- View their own schedule
- Register work time by type: regular, vacation, sick leave or care of a sick child (*VAB*)

**Admins**
- Manage employees and their schedules
- Set up a calendar per year, with holidays and the OB rules that apply to them
- Review work times and export timesheets as PDF

**Superadmins**
- Manage companies, worker limits and trial periods

The interface is available in Swedish and English and adapts to mobile and desktop screens, with a light and a dark theme. New companies can start a 30-day trial from the app.

## Tech stack

| Part | Technology |
| --- | --- |
| Client | Flutter, Dart, Provider |
| API | Python, Flask, SQLAlchemy |
| Database | SQLite in development, MySQL in production |
| Authentication | JWT, bcrypt |
| PDF export | `pdf` and `printing`, generated in the client |

## How OB pay is calculated

Each company defines its own OB types (OB1, OB2, OB3) per year. A type has a base multiplier and optional time ranges with their own multipliers, for example a higher rate after 18:15.

When a shift is registered, the API looks up which OB type applies to that date. For summaries, the shift is split into segments wherever a time range begins or ends, and each segment is weighted by its multiplier. If a year's rules change, existing shifts can be reclassified.

The logic is in [`pay_calculators.py`](web_service/utils/pay_calculators.py).

## Project structure

```
lib/
  admin/         Employees, schedules, year setup, PDF export
  worker/        Work times and personal schedule
  superadmin/    Company management
  everyone/      Login, registration, trial sign-up
  language/      Swedish and English translations
web_service/
  routes/        API endpoints, one blueprint per resource
  models/        SQLAlchemy models
  utils/         Authentication, OB pay and vacation logic
  tests/         API tests
```

## Running locally

You need Flutter (tested with 3.41) and Python (tested with 3.13).

**1. Start the API**

```bash
cd web_service
python -m venv .venv
.venv\Scripts\activate        # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
python app.py
```

The API runs on `http://127.0.0.1:5002` and uses a local SQLite database.

**2. Start the client** from the project root

```bash
flutter pub get
flutter run -d chrome
```

Start a trial from the login page to create a company and its first admin account.

The client connects to the local API by default. To use another server, add `--dart-define=API_BASE_URL=https://example.com`.

**3. Create a superadmin** (optional)

```bash
cd web_service
flask create-superadmin
```

## Tests

```bash
flutter test

cd web_service
pip install -r requirements-dev.txt
python -m pytest
```

The API tests cover permissions between companies and roles, login rate limiting, and the OB pay calculation.

## Access control

- Self-registration always creates a worker. Only admins and superadmins can give someone more access.
- Admins can only reach users in their own company. Workers can view colleagues' schedules but only change their own.
- Ten failed logins from the same address within five minutes block further attempts.
- In production the API refuses to start without its own secret keys.

## Deployment

The API runs on MySQL in production, behind nginx or on Google Cloud Run. See [`DEPLOYMENT_CONFIG.md`](web_service/DEPLOYMENT_CONFIG.md).
