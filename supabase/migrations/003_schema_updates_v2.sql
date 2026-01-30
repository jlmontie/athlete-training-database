-- Migration: 003_schema_updates_v2
-- Description: Adds equipment sizing columns, recovery HR, and HR monitoring preference
-- Based on client feedback for pre-test and workout flow updates

-- ============================================================================
-- ENUMS
-- ============================================================================

-- Equipment size enum for respirator masks and HR monitor straps
CREATE TYPE equipment_size AS ENUM ('small', 'medium', 'large');

-- ============================================================================
-- ATHLETES TABLE UPDATES
-- ============================================================================

-- Add equipment sizing columns
ALTER TABLE athletes 
ADD COLUMN head_size equipment_size,
ADD COLUMN chest_size equipment_size;

-- Add comments for documentation
COMMENT ON COLUMN athletes.head_size IS 'Size of respirator mask that fits the athlete (small, medium, large)';
COMMENT ON COLUMN athletes.chest_size IS 'Size of heart rate monitor strap that fits the athlete (small, medium, large)';

-- ============================================================================
-- METABOLIC RESULTS TABLE UPDATES
-- ============================================================================

-- Add recovery heart rate (calculated from recovery_at_percent and max_hr)
ALTER TABLE metabolic_results
ADD COLUMN recovery_hr INTEGER;

COMMENT ON COLUMN metabolic_results.recovery_hr IS 'Calculated recovery heart rate threshold for workout rest periods. Derived from recovery_at_percent and max_hr.';

-- ============================================================================
-- ATHLETE PROGRAMS TABLE UPDATES
-- ============================================================================

-- Add HR monitoring preference for workouts
-- When NULL or true: use HR monitoring with recovery_hr threshold
-- When false: skip HR monitoring (for exceptionally fit athletes)
ALTER TABLE athlete_programs
ADD COLUMN use_hr_monitoring BOOLEAN DEFAULT true;

COMMENT ON COLUMN athlete_programs.use_hr_monitoring IS 'Whether to use heart rate monitoring during workout rest periods. Default true. Set false for exceptionally fit athletes.';

-- ============================================================================
-- HELPER FUNCTION: Calculate Recovery HR
-- ============================================================================

-- Function to calculate recovery_hr based on recovery_at_percent and max_hr
-- This follows the client's logic:
--   < 85%: max_hr × 82%
--   85-91%: max_hr × 80%
--   ≥ 92%: max_hr × 77%
CREATE OR REPLACE FUNCTION calculate_recovery_hr(
    p_recovery_at_percent DECIMAL,
    p_max_hr INTEGER
) RETURNS INTEGER AS $$
BEGIN
    IF p_recovery_at_percent IS NULL OR p_max_hr IS NULL THEN
        RETURN NULL;
    END IF;
    
    IF p_recovery_at_percent < 85 THEN
        RETURN CEIL(p_max_hr * 0.82);
    ELSIF p_recovery_at_percent < 92 THEN
        RETURN CEIL(p_max_hr * 0.80);
    ELSE
        RETURN CEIL(p_max_hr * 0.77);
    END IF;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- ============================================================================
-- TRIGGER: Auto-calculate recovery_hr on metabolic_results insert/update
-- ============================================================================

CREATE OR REPLACE FUNCTION update_recovery_hr()
RETURNS TRIGGER AS $$
BEGIN
    -- Auto-calculate recovery_hr if not explicitly set and we have the required values
    IF NEW.recovery_hr IS NULL AND NEW.recovery_at_percent IS NOT NULL AND NEW.max_hr IS NOT NULL THEN
        NEW.recovery_hr := calculate_recovery_hr(NEW.recovery_at_percent, NEW.max_hr);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_recovery_hr
BEFORE INSERT OR UPDATE ON metabolic_results
FOR EACH ROW EXECUTE FUNCTION update_recovery_hr();

-- ============================================================================
-- BACKFILL: Calculate recovery_hr for existing metabolic results
-- ============================================================================

UPDATE metabolic_results
SET recovery_hr = calculate_recovery_hr(recovery_at_percent, max_hr)
WHERE recovery_hr IS NULL 
  AND recovery_at_percent IS NOT NULL 
  AND max_hr IS NOT NULL;
