---
name: Treadmill Program Database Schema
overview: Design a database schema for a treadmill training program app that supports multiple trainers, up to 6 concurrent athletes, pre-testing protocols, and workout tracking with intervention-level completion scoring.
todos:
  - id: finalize-schema
    content: Finalize database schema based on feedback
    status: pending
  - id: create-migrations
    content: Create SQL migration scripts for chosen database
    status: pending
  - id: import-script
    content: Build Python script to import Excel data as seed data
    status: pending
  - id: setup-auth
    content: Configure trainer authentication
    status: pending
  - id: ui-development
    content: Begin web app UI development
    status: pending
---

# Treadmill Training Program - Database Schema Plan

## Summary

Based on analysis of the Excel program structure and your requirements, here is a proposed database schema that will support:

- Multiple trainers with simple authentication
- Pre-test protocols (4 types: Line, Standard, Returning, Returning Female)
- Program assignment based on metabolic test results
- Workout tracking with intervention-level scoring, speed selection, notes, and timestamps
- Up to 6 athletes training concurrently

---

## Database Recommendation

Given your cost sensitivity and eventual mobile app plans, I recommend two options:

| Option | Best For | Cost | Mobile Ready |
|--------|----------|------|--------------|
| **SQLite** | Simplest, single-device deployment | $0 | Limited (requires sync layer) |
| **Supabase** | Multi-device, real-time updates | Free tier (500MB DB, 50K users) | Excellent (built-in SDKs) |

**Recommendation**: Start with **Supabase** - the free tier is generous, it provides authentication out-of-the-box, and has excellent mobile SDKs for future expansion. If the free tier is exceeded, costs are predictable (~$25/month for Pro).

---

## Entity Relationship Diagram

```mermaid
erDiagram
    trainers {
        uuid id PK
        string email UK
        string password_hash
        string name
        timestamp created_at
    }
    
    athletes {
        uuid id PK
        string name
        string gender
        string sport
        string position
        date birth_date
        timestamp created_at
    }
    
    pretest_types {
        int id PK
        string code UK
        string name
        string description
    }
    
    pretest_sessions {
        uuid id PK
        uuid athlete_id FK
        uuid trainer_id FK
        int pretest_type_id FK
        date session_date
        string status
        timestamp created_at
    }
    
    pretest_step_results {
        uuid id PK
        uuid pretest_session_id FK
        int step_number
        int completion_level
        string notes
        timestamp completed_at
    }
    
    metabolic_results {
        uuid id PK
        uuid pretest_session_id FK
        int at_hr
        int max_hr
        decimal at_max_percent
        int recovery_hr_2min
        decimal recovery_at_percent
        string recommended_program
        string metabolic_category
    }
    
    programs {
        int id PK
        string code UK
        string name
        string athlete_type
        string level
        string metabolic_category
        int total_workouts
    }
    
    program_workouts {
        int id PK
        int program_id FK
        int workout_number
        string name
    }
    
    workout_exercises {
        int id PK
        int program_workout_id FK
        int sequence
        int num_runs
        decimal incline
        decimal speed_col1
        decimal speed_col2
        decimal speed_col3
        string time_pattern
        string notes
        string exercise_type
    }
    
    athlete_programs {
        uuid id PK
        uuid athlete_id FK
        int program_id FK
        uuid assigned_by FK
        date start_date
        date end_date
        string status
    }
    
    workout_sessions {
        uuid id PK
        uuid athlete_program_id FK
        int program_workout_id FK
        uuid trainer_id FK
        timestamp started_at
        timestamp completed_at
        string status
        string session_notes
    }
    
    exercise_results {
        uuid id PK
        uuid workout_session_id FK
        int workout_exercise_id FK
        int completion_level
        int speed_column_used
        string notes
        timestamp completed_at
    }

    trainers ||--o{ pretest_sessions : conducts
    trainers ||--o{ workout_sessions : supervises
    trainers ||--o{ athlete_programs : assigns
    
    athletes ||--o{ pretest_sessions : takes
    athletes ||--o{ athlete_programs : enrolled_in
    
    pretest_types ||--o{ pretest_sessions : categorizes
    
    pretest_sessions ||--o{ pretest_step_results : contains
    pretest_sessions ||--|| metabolic_results : produces
    
    programs ||--o{ program_workouts : contains
    programs ||--o{ athlete_programs : used_in
    
    program_workouts ||--o{ workout_exercises : contains
    program_workouts ||--o{ workout_sessions : instantiated_as
    
    athlete_programs ||--o{ workout_sessions : tracks
    
    workout_sessions ||--o{ exercise_results : contains
    workout_exercises ||--o{ exercise_results : measured_by
```

---

## Key Tables Explained

### Core Entities

| Table | Purpose |
|-------|---------|
| `trainers` | User accounts with simple email/password auth |
| `athletes` | Athlete profiles (name, gender, sport, position) |
| `programs` | 36+ program definitions imported from Excel (e.g., "Dev Line-Standard", "Adv-LA") |
| `pretest_types` | 4 pre-test categories (Line, Standard, Ret, Ret Female) |

### Program Structure (Reference Data)

| Table | Purpose |
|-------|---------|
| `program_workouts` | Individual workouts within a program (e.g., Workout #2, #3, #4). Each program contains 6-10 sequential workouts that athletes progress through. Links to parent `programs` table. |
| `workout_exercises` | Individual exercise rows within a workout. Stores the treadmill settings: number of runs, incline, three speed columns (for progression options), time pattern (e.g., ":06/:06/:06"), exercise type (regular, hold, box runs, speedwork), and any special notes (e.g., "Hip Flexion"). This is the core reference data that defines what the athlete must perform. |

### Pre-Test Tracking

| Table | Purpose |
|-------|---------|
| `pretest_sessions` | Individual pre-test instances |
| `pretest_step_results` | Results for each diagnostic step (completion level 0-3) |
| `metabolic_results` | Heart rate measurements and calculated percentages |

### Workout Tracking

| Table | Purpose |
|-------|---------|
| `athlete_programs` | Links athletes to assigned programs |
| `workout_sessions` | Individual workout instances with timestamps |
| `exercise_results` | Per-exercise results with completion level, speed column used, notes |

### Completion Level Enum

```
0 = Complete (no intervention)
1 = Slight touch needed
2 = Supportive push needed
3 = Physical removal (failure)
```

---

## Data Import Strategy

The Excel workbook contains:

- **4 pre-test protocols** with ~30 steps each
- **36+ training programs** with 6-10 workouts each
- **~15-25 exercises per workout**

This reference data (~3,000-5,000 rows) will be imported once as seed data into `programs`, `program_workouts`, and `workout_exercises` tables.

---

## Next Steps

1. Finalize schema based on your feedback
2. Create SQL migration scripts (or Supabase schema)
3. Build data import script to parse Excel into database
4. Set up authentication
5. Begin UI development