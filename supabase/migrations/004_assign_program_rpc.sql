-- Migration: 004_assign_program_rpc
-- Description: Adds atomic RPC function for assigning programs to athletes
-- Solves race condition where pause + insert could partially fail

-- ============================================================================
-- RPC FUNCTION: assign_program_to_athlete
-- ============================================================================

-- Atomically assigns a program to an athlete:
-- 1. Pauses any existing active program (if found)
-- 2. Determines the first workout number for the program
-- 3. Creates the new program assignment
-- 
-- All steps run in a single transaction - if any step fails, everything rolls back.

CREATE OR REPLACE FUNCTION assign_program_to_athlete(
    p_athlete_id UUID,
    p_program_id INTEGER,
    p_trainer_id UUID,
    p_pretest_session_id UUID DEFAULT NULL,
    p_use_hr_monitoring BOOLEAN DEFAULT TRUE,
    p_notes TEXT DEFAULT NULL
) RETURNS TABLE (
    new_program_id UUID,
    paused_program_id UUID
) AS $$
DECLARE
    v_first_workout_number INTEGER;
    v_new_id UUID;
    v_paused_id UUID;
BEGIN
    -- Step 1: Pause any existing active program for this athlete
    UPDATE athlete_programs 
    SET status = 'paused'
    WHERE athlete_id = p_athlete_id 
      AND status = 'active'
    RETURNING id INTO v_paused_id;
    
    -- Step 2: Get the first workout number for this program
    -- Programs typically start at workout #2 (workout #1 is pre-test)
    SELECT workout_number INTO v_first_workout_number
    FROM program_workouts 
    WHERE program_id = p_program_id 
    ORDER BY workout_number ASC
    LIMIT 1;
    
    -- Default to 2 if no workouts found (shouldn't happen, but safe fallback)
    IF v_first_workout_number IS NULL THEN
        v_first_workout_number := 2;
    END IF;
    
    -- Step 3: Create the new program assignment
    INSERT INTO athlete_programs (
        athlete_id,
        program_id,
        assigned_by,
        pretest_session_id,
        status,
        current_workout_number,
        use_hr_monitoring,
        notes
    ) VALUES (
        p_athlete_id,
        p_program_id,
        p_trainer_id,
        p_pretest_session_id,
        'active',
        v_first_workout_number,
        p_use_hr_monitoring,
        p_notes
    )
    RETURNING id INTO v_new_id;
    
    -- Return both IDs for the caller
    RETURN QUERY SELECT v_new_id, v_paused_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION assign_program_to_athlete TO authenticated;

-- Add comment for documentation
COMMENT ON FUNCTION assign_program_to_athlete IS 
'Atomically assigns a program to an athlete. Pauses any existing active program first. 
Returns the new program ID and the paused program ID (if any). 
All operations run in a single transaction for data consistency.';
