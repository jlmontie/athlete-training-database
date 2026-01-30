# Athlete Treadmill Training Program

A web application for administering treadmill training programs to athletes. Designed for trainers to manage up to 6 athletes simultaneously with a minimal, intuitive interface.

## Features

- **Pre-Testing**: Administer diagnostic pre-tests to determine athlete physical parameters
- **Program Assignment**: Automatically recommend training programs based on metabolic test results
- **Workout Tracking**: Log exercise completion with intervention-level scoring
- **Multi-Athlete Support**: Manage up to 6 concurrent athletes per session

## Tech Stack

- **Database**: Supabase (PostgreSQL)
- **Authentication**: Supabase Auth
- **Frontend**: TBD

## Database Setup (Supabase)

### 1. Create a Supabase Project

1. Go to [supabase.com](https://supabase.com) and create a free account
2. Click "New Project" and configure:
   - Project name: `athlete-training`
   - Database password: (save this securely)
   - Region: Choose closest to your location
3. Wait for the project to initialize (~2 minutes)

### 2. Run Database Migrations

1. Go to the **SQL Editor** in your Supabase dashboard
2. Copy and paste the contents of `supabase/migrations/001_initial_schema.sql`
3. Click "Run" to create the schema
4. Copy and paste the contents of `supabase/migrations/002_seed_programs.sql`
5. Click "Run" to import the program data

### 3. Verify Installation

Run this query in the SQL Editor to verify:

```sql
SELECT 
    (SELECT COUNT(*) FROM programs) as programs,
    (SELECT COUNT(*) FROM program_workouts) as workouts,
    (SELECT COUNT(*) FROM workout_exercises) as exercises,
    (SELECT COUNT(*) FROM pretest_steps) as pretest_steps;
```

Expected output:
| programs | workouts | exercises | pretest_steps |
|----------|----------|-----------|---------------|
| 36       | 258      | 1988      | 52            |

### 4. Create a Trainer Account

1. Go to **Authentication** > **Users** in Supabase dashboard
2. Click "Add User" > "Create New User"
3. Enter email and password
4. After creation, run this SQL to create the trainer profile:

```sql
INSERT INTO trainers (auth_user_id, email, name)
SELECT id, email, 'Your Name'
FROM auth.users
WHERE email = 'your-email@example.com';
```

## Project Structure

```
athlete-training/
├── docs/
│   └── treadmill-program.xlsx    # Original program data
├── scripts/
│   └── import_excel_to_sql.py    # Excel to SQL converter
├── supabase/
│   └── migrations/
│       ├── 001_initial_schema.sql    # Database schema
│       └── 002_seed_programs.sql     # Program seed data
└── README.md
```

## Data Model

### Completion Levels

When logging exercise results, trainers record the intervention level:

| Level | Name | Description |
|-------|------|-------------|
| 0 | Complete | No intervention needed from trainer |
| 1 | Slight Touch | Needed slight touch to keep on treadmill |
| 2 | Push | Needed supportive push to stay on |
| 3 | Failure | Physically removed to prevent injury |

### Program Categories

Programs are organized by:
- **Athlete Type**: Line (linemen), Standard, Female
- **Level**: Dev, Red, Standard, Adv, II, III
- **Metabolic Category**: LA, Standard, Low

## Re-importing Excel Data

If the Excel program is updated, regenerate the seed file:

```bash
# Activate virtual environment
source .venv/bin/activate

# Run import script
python scripts/import_excel_to_sql.py
```

Then re-run `002_seed_programs.sql` in Supabase (after truncating existing data).

## Environment Variables

Create a `.env` file (not committed to git):

```
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-anon-key
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

Find these values in Supabase: **Settings** > **API**
