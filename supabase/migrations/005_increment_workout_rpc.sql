-- Migration: 005_increment_workout_rpc
-- Description: Adds atomic RPC function for incrementing workout numbers
-- Solves race condition in workout completion where concurrent updates could corrupt workout numbers

-- ============================================================================
-- RPC FUNCTION: increment_workout_number
-- ============================================================================

-- Atomically increments the current_workout_number for an athlete program
-- when a workout session is completed. Includes validation to ensure the
-- session belongs to the program before incrementing.
--
-- This prevents race conditions where multiple concurrent workout completions
-- could result in:
-- - Skipped workout numbers
-- - Duplicate workout numbers
-- - Lost workout progress

CREATE OR REPLACE FUNCTION increment_workout_number(
    p_athlete_program_id UUID,
    p_session_id UUID
) RETURNS INTEGER AS $$
DECLARE
    v_new_workout_number INTEGER;
BEGIN
    -- Verify the session belongs to this athlete program
    -- This prevents malicious or incorrect calls from incrementing unrelated programs
    IF NOT EXISTS (
        SELECT 1 
        FROM workout_sessions 
        WHERE id = p_session_id 
          AND athlete_program_id = p_athlete_program_id
    ) THEN
        RAISE EXCEPTION 'Session % does not belong to athlete program %', 
            p_session_id, p_athlete_program_id;
    END IF;
    
    -- Atomically increment the workout number and return the new value
    -- Using COALESCE to handle null values (shouldn't happen, but defensive)
    UPDATE athlete_programs
    SET current_workout_number = COALESCE(current_workout_number, 1) + 1
    WHERE id = p_athlete_program_id
    RETURNING current_workout_number INTO v_new_workout_number;
    
    -- Return the new workout number for confirmation
    RETURN v_new_workout_number;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION increment_workout_number TO authenticated;

-- Add comment for documentation
COMMENT ON FUNCTION increment_workout_number IS 
'Atomically increments the current workout number for an athlete program.
Validates that the session belongs to the program before incrementing.
Returns the new workout number.
Prevents race conditions in concurrent workout completions.';
