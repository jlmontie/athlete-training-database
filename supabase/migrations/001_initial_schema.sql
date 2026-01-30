-- Treadmill Training Program Database Schema
-- Migration: 001_initial_schema
-- Description: Creates all tables for the athlete treadmill training application

-- ============================================================================
-- EXTENSIONS
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================================================
-- ENUMS
-- ============================================================================

-- Completion levels for exercises (trainer intervention scale)
CREATE TYPE completion_level AS ENUM (
    'complete',      -- 0: No intervention needed
    'slight_touch',  -- 1: Needed slight touch from trainer
    'push',          -- 2: Needed supportive push to stay on
    'failure'        -- 3: Physically removed to prevent injury
);

-- Session status tracking
CREATE TYPE session_status AS ENUM (
    'scheduled',
    'in_progress',
    'completed',
    'cancelled'
);

-- Program assignment status
CREATE TYPE program_status AS ENUM (
    'active',
    'completed',
    'paused',
    'cancelled'
);

-- Athlete gender
CREATE TYPE gender AS ENUM (
    'male',
    'female'
);

-- Exercise types found in the program
CREATE TYPE exercise_type AS ENUM (
    'run',
    'hold',
    'run_hold',
    'run_hold_run',
    'run_rest_run',
    'box_runs',
    'speedwork',
    'hip_flexion',
    'hip_extension'
);

-- Metabolic category for program selection
CREATE TYPE metabolic_category AS ENUM (
    'la',        -- High lactate acid / needs more conditioning
    'standard',  -- Standard metabolic needs
    'low'        -- Low metabolic needs
);

-- ============================================================================
-- CORE ENTITIES
-- ============================================================================

-- Trainers table (links to Supabase Auth)
CREATE TABLE trainers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    auth_user_id UUID UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Athletes table
CREATE TABLE athletes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL,
    gender gender NOT NULL,
    sport TEXT,
    position TEXT,
    birth_date DATE,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Pre-test type definitions (4 types from Excel)
CREATE TABLE pretest_types (
    id SERIAL PRIMARY KEY,
    code TEXT UNIQUE NOT NULL,  -- 'line', 'standard', 'ret', 'ret_female'
    name TEXT NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Program definitions (imported from Excel sheets)
CREATE TABLE programs (
    id SERIAL PRIMARY KEY,
    code TEXT UNIQUE NOT NULL,  -- e.g., 'dev_line_standard', 'adv_la'
    name TEXT NOT NULL,         -- e.g., 'Developmental Lineman / Standard Metabolic'
    athlete_type TEXT NOT NULL, -- 'line', 'standard', 'female'
    level TEXT NOT NULL,        -- 'dev', 'red', 'standard', 'adv', 'ii', 'iii'
    metabolic_category metabolic_category NOT NULL,
    total_workouts INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- PROGRAM STRUCTURE (REFERENCE DATA)
-- ============================================================================

-- Individual workouts within a program
CREATE TABLE program_workouts (
    id SERIAL PRIMARY KEY,
    program_id INTEGER NOT NULL REFERENCES programs(id) ON DELETE CASCADE,
    workout_number INTEGER NOT NULL,  -- e.g., 2, 3, 4, 5...
    name TEXT,                        -- Optional workout name
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(program_id, workout_number)
);

-- Individual exercises within a workout
CREATE TABLE workout_exercises (
    id SERIAL PRIMARY KEY,
    program_workout_id INTEGER NOT NULL REFERENCES program_workouts(id) ON DELETE CASCADE,
    sequence INTEGER NOT NULL,        -- Order within the workout
    num_runs INTEGER NOT NULL DEFAULT 1,
    incline DECIMAL(4,1),             -- Treadmill incline (0-30)
    speed_col1 DECIMAL(4,1),          -- Speed option 1 (lowest)
    speed_col2 DECIMAL(4,1),          -- Speed option 2 (middle)
    speed_col3 DECIMAL(4,1),          -- Speed option 3 (highest)
    time_pattern TEXT,                -- e.g., ':06', ':05/:08', ':06/:06/:06'
    exercise_type exercise_type DEFAULT 'run',
    notes TEXT,                       -- e.g., 'Hip Flexion', 'Super Set with Above'
    is_male_speed BOOLEAN DEFAULT TRUE,  -- For speedwork sections with gender-specific speeds
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(program_workout_id, sequence)
);

-- ============================================================================
-- PRE-TEST TRACKING
-- ============================================================================

-- Pre-test step definitions (reference data from Excel)
CREATE TABLE pretest_steps (
    id SERIAL PRIMARY KEY,
    pretest_type_id INTEGER NOT NULL REFERENCES pretest_types(id) ON DELETE CASCADE,
    step_number INTEGER NOT NULL,
    num_runs INTEGER NOT NULL DEFAULT 1,
    incline DECIMAL(4,1),
    speed DECIMAL(4,1),
    time_pattern TEXT,
    gate_instruction TEXT,  -- e.g., 'Move to Developmental Program'
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(pretest_type_id, step_number)
);

-- Individual pre-test sessions
CREATE TABLE pretest_sessions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    athlete_id UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    trainer_id UUID NOT NULL REFERENCES trainers(id),
    pretest_type_id INTEGER NOT NULL REFERENCES pretest_types(id),
    session_date DATE NOT NULL DEFAULT CURRENT_DATE,
    status session_status NOT NULL DEFAULT 'scheduled',
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Results for each pre-test step
CREATE TABLE pretest_step_results (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    pretest_session_id UUID NOT NULL REFERENCES pretest_sessions(id) ON DELETE CASCADE,
    pretest_step_id INTEGER NOT NULL REFERENCES pretest_steps(id),
    completion_level completion_level NOT NULL DEFAULT 'complete',
    notes TEXT,
    completed_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(pretest_session_id, pretest_step_id)
);

-- Metabolic test results (heart rate measurements)
CREATE TABLE metabolic_results (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    pretest_session_id UUID UNIQUE NOT NULL REFERENCES pretest_sessions(id) ON DELETE CASCADE,
    at_hr INTEGER,                    -- Anaerobic Threshold Heart Rate
    max_hr INTEGER,                   -- Maximum Heart Rate
    at_max_percent DECIMAL(5,2),      -- A.T./Max % (calculated)
    recovery_hr_2min INTEGER,         -- 2 minute Recovery Heart Rate
    recovery_at_percent DECIMAL(5,2), -- Recovery/A.T. % (calculated)
    recommended_program_id INTEGER REFERENCES programs(id),
    metabolic_category metabolic_category,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- WORKOUT TRACKING
-- ============================================================================

-- Athlete program assignments
CREATE TABLE athlete_programs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    athlete_id UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    program_id INTEGER NOT NULL REFERENCES programs(id),
    assigned_by UUID NOT NULL REFERENCES trainers(id),
    pretest_session_id UUID REFERENCES pretest_sessions(id),  -- Link to the pre-test that determined this program
    start_date DATE NOT NULL DEFAULT CURRENT_DATE,
    end_date DATE,
    status program_status NOT NULL DEFAULT 'active',
    current_workout_number INTEGER DEFAULT 2,  -- Track progress (workouts start at #2)
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Individual workout sessions
CREATE TABLE workout_sessions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    athlete_program_id UUID NOT NULL REFERENCES athlete_programs(id) ON DELETE CASCADE,
    program_workout_id INTEGER NOT NULL REFERENCES program_workouts(id),
    trainer_id UUID NOT NULL REFERENCES trainers(id),
    scheduled_date DATE,
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    status session_status NOT NULL DEFAULT 'scheduled',
    session_notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Individual exercise results within a workout session
CREATE TABLE exercise_results (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    workout_session_id UUID NOT NULL REFERENCES workout_sessions(id) ON DELETE CASCADE,
    workout_exercise_id INTEGER NOT NULL REFERENCES workout_exercises(id),
    completion_level completion_level NOT NULL DEFAULT 'complete',
    speed_column_used INTEGER CHECK (speed_column_used BETWEEN 1 AND 3),  -- Which speed option was used
    actual_speed DECIMAL(4,1),        -- Actual speed if different from preset
    actual_incline DECIMAL(4,1),      -- Actual incline if different from preset
    notes TEXT,
    completed_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(workout_session_id, workout_exercise_id)
);

-- ============================================================================
-- INDEXES FOR PERFORMANCE
-- ============================================================================

-- Athletes
CREATE INDEX idx_athletes_name ON athletes(name);
CREATE INDEX idx_athletes_sport ON athletes(sport);

-- Pre-test sessions
CREATE INDEX idx_pretest_sessions_athlete ON pretest_sessions(athlete_id);
CREATE INDEX idx_pretest_sessions_trainer ON pretest_sessions(trainer_id);
CREATE INDEX idx_pretest_sessions_date ON pretest_sessions(session_date);
CREATE INDEX idx_pretest_sessions_status ON pretest_sessions(status);

-- Athlete programs
CREATE INDEX idx_athlete_programs_athlete ON athlete_programs(athlete_id);
CREATE INDEX idx_athlete_programs_status ON athlete_programs(status);

-- Workout sessions
CREATE INDEX idx_workout_sessions_athlete_program ON workout_sessions(athlete_program_id);
CREATE INDEX idx_workout_sessions_trainer ON workout_sessions(trainer_id);
CREATE INDEX idx_workout_sessions_status ON workout_sessions(status);
CREATE INDEX idx_workout_sessions_scheduled ON workout_sessions(scheduled_date);

-- Exercise results
CREATE INDEX idx_exercise_results_session ON exercise_results(workout_session_id);
CREATE INDEX idx_exercise_results_completion ON exercise_results(completion_level);

-- ============================================================================
-- UPDATED_AT TRIGGER FUNCTION
-- ============================================================================

CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Apply trigger to tables with updated_at
CREATE TRIGGER update_trainers_updated_at BEFORE UPDATE ON trainers
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_athletes_updated_at BEFORE UPDATE ON athletes
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_pretest_sessions_updated_at BEFORE UPDATE ON pretest_sessions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_metabolic_results_updated_at BEFORE UPDATE ON metabolic_results
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_athlete_programs_updated_at BEFORE UPDATE ON athlete_programs
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_workout_sessions_updated_at BEFORE UPDATE ON workout_sessions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ============================================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================================

-- Enable RLS on all tables
ALTER TABLE trainers ENABLE ROW LEVEL SECURITY;
ALTER TABLE athletes ENABLE ROW LEVEL SECURITY;
ALTER TABLE pretest_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE programs ENABLE ROW LEVEL SECURITY;
ALTER TABLE program_workouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE workout_exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE pretest_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE pretest_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE pretest_step_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE metabolic_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE athlete_programs ENABLE ROW LEVEL SECURITY;
ALTER TABLE workout_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE exercise_results ENABLE ROW LEVEL SECURITY;

-- Policies: All authenticated trainers can read/write all data
-- (In production, you may want more granular policies)

-- Trainers can see their own profile
CREATE POLICY "Trainers can view own profile" ON trainers
    FOR SELECT USING (auth.uid() = auth_user_id);

CREATE POLICY "Trainers can update own profile" ON trainers
    FOR UPDATE USING (auth.uid() = auth_user_id);

-- All authenticated users can read reference data
CREATE POLICY "Anyone can read pretest_types" ON pretest_types
    FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Anyone can read programs" ON programs
    FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Anyone can read program_workouts" ON program_workouts
    FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Anyone can read workout_exercises" ON workout_exercises
    FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Anyone can read pretest_steps" ON pretest_steps
    FOR SELECT USING (auth.role() = 'authenticated');

-- Authenticated trainers can manage athletes and sessions
CREATE POLICY "Trainers can manage athletes" ON athletes
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage pretest_sessions" ON pretest_sessions
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage pretest_step_results" ON pretest_step_results
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage metabolic_results" ON metabolic_results
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage athlete_programs" ON athlete_programs
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage workout_sessions" ON workout_sessions
    FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Trainers can manage exercise_results" ON exercise_results
    FOR ALL USING (auth.role() = 'authenticated');

-- ============================================================================
-- SEED DATA: Pre-test Types
-- ============================================================================

INSERT INTO pretest_types (code, name, description) VALUES
    ('line', 'Lineman Pre-Test', 'Pre-test for larger athletes like football linemen with lower aerobic capacity requirements'),
    ('standard', 'Standard Pre-Test', 'Standard pre-test for most athletes'),
    ('ret', 'Returning Pre-Test', 'Pre-test for returning athletes who have previously completed the program'),
    ('ret_female', 'Returning Female Pre-Test', 'Pre-test for returning female athletes');
