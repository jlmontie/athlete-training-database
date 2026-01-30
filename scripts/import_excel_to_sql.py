#!/usr/bin/env python3
"""
Import treadmill program data from Excel to SQL seed file.

This script parses the Excel workbook and generates SQL INSERT statements
for importing into Supabase.

Usage:
    python scripts/import_excel_to_sql.py

Output:
    supabase/migrations/002_seed_programs.sql
"""

import re
from pathlib import Path
from typing import Optional
import pandas as pd

# Paths
EXCEL_PATH = Path(__file__).parent.parent / "docs" / "treadmill-program.xlsx"
OUTPUT_PATH = Path(__file__).parent.parent / "supabase" / "migrations" / "002_seed_programs.sql"

# Pre-test sheets
PRETEST_SHEETS = ["Pre Line", "Pre", "Pre Ret", "Pre Ret Female"]
PRETEST_CODES = ["line", "standard", "ret", "ret_female"]

# Program sheet patterns - map sheet names to program attributes
def parse_program_sheet_name(sheet_name: str) -> Optional[dict]:
    """Parse a program sheet name into its components."""
    
    # Skip non-program sheets
    if sheet_name.startswith("Pre") or sheet_name in ["All Together", "All Together (2)", "Total"]:
        return None
    
    # Patterns for different program types
    # Format: "{Level} {AthleteType}-{MetabolicCategory}"
    # Examples: "Dev Line-Standard", "Adv-LA", "II Female-Low"
    
    parts = sheet_name.split("-")
    if len(parts) != 2:
        print(f"Warning: Could not parse sheet name: {sheet_name}")
        return None
    
    prefix = parts[0].strip()
    metabolic = parts[1].strip().lower()
    
    # Map metabolic category
    metabolic_map = {
        "la": "la",
        "standard": "standard",
        "stan": "standard",
        "low": "low"
    }
    metabolic_category = metabolic_map.get(metabolic, "standard")
    
    # Parse prefix for level and athlete type
    athlete_type = "standard"
    level = "standard"
    
    # Check for athlete type indicators
    if "Line" in prefix or "Lineman" in prefix:
        athlete_type = "line"
        prefix = prefix.replace("Lineman", "").replace("Line", "").strip()
    elif "Female" in prefix:
        athlete_type = "female"
        prefix = prefix.replace("Female", "").strip()
    
    # Map level
    level_map = {
        "Dev": "dev",
        "Developmental": "dev",
        "Dev Leg Strength": "dev_leg",
        "Red": "red",
        "Reduced": "red",
        "Standard": "standard",
        "Stan": "standard",
        "Adv": "adv",
        "Advanced": "adv",
        "II": "ii",
        "III": "iii"
    }
    
    level = level_map.get(prefix.strip(), prefix.lower().replace(" ", "_"))
    
    # Generate code
    code = f"{level}_{athlete_type}_{metabolic_category}".replace("__", "_")
    
    return {
        "code": code,
        "name": sheet_name,
        "athlete_type": athlete_type,
        "level": level,
        "metabolic_category": metabolic_category
    }


def parse_time_pattern(time_val) -> str:
    """Parse time value from Excel."""
    if pd.isna(time_val):
        return ""
    return str(time_val).strip()


def parse_speed(speed_val) -> Optional[float]:
    """Parse speed value, handling ranges like '9.5-11.5'."""
    if pd.isna(speed_val):
        return None
    
    speed_str = str(speed_val).strip()
    
    # Handle ranges - take the first value
    if "-" in speed_str and not speed_str.startswith("-"):
        speed_str = speed_str.split("-")[0]
    
    try:
        return float(speed_str)
    except ValueError:
        return None


def parse_exercise_type(notes: str, time_pattern: str) -> str:
    """Determine exercise type from notes and time pattern."""
    notes_lower = notes.lower() if notes else ""
    time_lower = time_pattern.lower() if time_pattern else ""
    
    if "box run" in notes_lower:
        return "box_runs"
    if "speedwork" in notes_lower:
        return "speedwork"
    if "hip flex" in notes_lower:
        return "hip_flexion"
    if "hip ext" in notes_lower:
        return "hip_extension"
    if "run/hold/run" in time_lower or "(run/hold/run)" in notes_lower:
        return "run_hold_run"
    if "run/rest/run" in time_lower or "(run/rest/run)" in notes_lower:
        return "run_rest_run"
    if "run/hold" in time_lower or "(run/hold)" in notes_lower:
        return "run_hold"
    if "(hold)" in time_lower or "hold" in notes_lower:
        return "hold"
    
    return "run"


def parse_workout_sheet(df: pd.DataFrame, program_id: int) -> tuple[list[dict], list[dict]]:
    """Parse a workout sheet and extract workouts and exercises."""
    workouts = []
    exercises = []
    
    current_workout = None
    current_workout_id = None
    exercise_sequence = 0
    workout_counter = 0
    
    for idx, row in df.iterrows():
        # Check for workout header (e.g., "Workout #2")
        col1_val = str(row.iloc[1]) if not pd.isna(row.iloc[1]) else ""
        
        if "Workout #" in col1_val:
            workout_counter += 1
            # Use sequential counter instead of Excel label (Excel has duplicates)
            # First workout is typically #2 in the Excel sheets
            workout_num = workout_counter + 1
            
            current_workout = {
                "program_id": program_id,
                "workout_number": workout_num,
                "name": f"Workout #{workout_num}"  # Normalize the name
            }
            workouts.append(current_workout)
            current_workout_id = len(workouts)
            exercise_sequence = 0
            continue
        
        # Check for speedwork section
        if "Speedwork" in col1_val:
            # Mark that we're in speedwork section (handled in exercise parsing)
            continue
        
        # Check for exercise row (has numeric # Runs value)
        try:
            num_runs = int(row.iloc[1]) if not pd.isna(row.iloc[1]) else None
        except (ValueError, TypeError):
            num_runs = None
        
        if num_runs is not None and current_workout_id is not None:
            exercise_sequence += 1
            
            # Parse exercise data
            incline = float(row.iloc[2]) if not pd.isna(row.iloc[2]) else None
            
            # Speed columns vary by sheet format
            speed1 = parse_speed(row.iloc[3])
            speed2 = parse_speed(row.iloc[4]) if len(row) > 4 else None
            speed3 = parse_speed(row.iloc[5]) if len(row) > 5 else None
            
            # Time is usually in the last data column before "Complete"
            time_pattern = parse_time_pattern(row.iloc[6]) if len(row) > 6 else ""
            if not time_pattern:
                time_pattern = parse_time_pattern(row.iloc[4]) if len(row) > 4 else ""
            
            # Look for notes in the next row or same row
            notes = ""
            if idx + 1 < len(df):
                next_row = df.iloc[idx + 1]
                next_col1 = str(next_row.iloc[1]) if not pd.isna(next_row.iloc[1]) else ""
                # Check if it's a note row (not a number, not a workout header)
                if next_col1 and not next_col1.replace(".", "").isdigit() and "Workout" not in next_col1:
                    if "Box Run" in next_col1 or "(" in next_col1:
                        notes = next_col1
            
            exercise_type = parse_exercise_type(notes, time_pattern)
            
            exercise = {
                "program_workout_id": current_workout_id,
                "sequence": exercise_sequence,
                "num_runs": num_runs,
                "incline": incline,
                "speed_col1": speed1,
                "speed_col2": speed2,
                "speed_col3": speed3,
                "time_pattern": time_pattern,
                "exercise_type": exercise_type,
                "notes": notes if notes else None
            }
            exercises.append(exercise)
    
    return workouts, exercises


def parse_pretest_sheet(df: pd.DataFrame, pretest_type_id: int) -> list[dict]:
    """Parse a pre-test sheet and extract steps."""
    steps = []
    step_number = 0
    
    # Pre-test steps are typically in rows 6-32
    for idx in range(5, 33):
        if idx >= len(df):
            break
            
        row = df.iloc[idx]
        
        # Check for exercise row (has numeric # Runs value)
        try:
            num_runs = int(row.iloc[1]) if not pd.isna(row.iloc[1]) else None
        except (ValueError, TypeError):
            num_runs = None
        
        if num_runs is not None:
            step_number += 1
            
            incline = float(row.iloc[2]) if not pd.isna(row.iloc[2]) else None
            speed = parse_speed(row.iloc[3])
            time_pattern = parse_time_pattern(row.iloc[4])
            
            # Check for gate instruction in column 1 of next row
            gate_instruction = None
            if idx + 1 < len(df):
                next_row = df.iloc[idx + 1]
                next_col1 = str(next_row.iloc[1]) if not pd.isna(next_row.iloc[1]) else ""
                if "Move to" in next_col1 or "Program" in next_col1:
                    gate_instruction = next_col1.strip("()")
            
            step = {
                "pretest_type_id": pretest_type_id,
                "step_number": step_number,
                "num_runs": num_runs,
                "incline": incline,
                "speed": speed,
                "time_pattern": time_pattern,
                "gate_instruction": gate_instruction
            }
            steps.append(step)
    
    return steps


def escape_sql_string(s: str) -> str:
    """Escape single quotes for SQL."""
    if s is None:
        return "NULL"
    return "'" + str(s).replace("'", "''") + "'"


def format_decimal(val) -> str:
    """Format decimal value for SQL."""
    if val is None:
        return "NULL"
    return str(val)


def generate_sql():
    """Main function to generate SQL seed file."""
    
    print(f"Reading Excel file: {EXCEL_PATH}")
    xlsx = pd.ExcelFile(EXCEL_PATH)
    
    all_programs = []
    all_workouts = []
    all_exercises = []
    all_pretest_steps = []
    
    # Parse pre-test sheets
    print("\nParsing pre-test sheets...")
    for i, sheet_name in enumerate(PRETEST_SHEETS):
        pretest_type_id = i + 1  # IDs start at 1 from seed data
        df = pd.read_excel(xlsx, sheet_name=sheet_name, header=None)
        steps = parse_pretest_sheet(df, pretest_type_id)
        all_pretest_steps.extend(steps)
        print(f"  {sheet_name}: {len(steps)} steps")
    
    # Parse program sheets
    print("\nParsing program sheets...")
    program_id = 0
    workout_id_offset = 0
    
    for sheet_name in xlsx.sheet_names:
        program_info = parse_program_sheet_name(sheet_name)
        if program_info is None:
            continue
        
        program_id += 1
        program_info["id"] = program_id
        
        df = pd.read_excel(xlsx, sheet_name=sheet_name, header=None)
        workouts, exercises = parse_workout_sheet(df, program_id)
        
        # Update workout IDs to be globally unique
        for workout in workouts:
            workout["id"] = workout_id_offset + workouts.index(workout) + 1
        
        # Update exercise workout references
        for exercise in exercises:
            exercise["program_workout_id"] = workout_id_offset + exercise["program_workout_id"]
        
        workout_id_offset += len(workouts)
        
        program_info["total_workouts"] = len(workouts)
        all_programs.append(program_info)
        all_workouts.extend(workouts)
        all_exercises.extend(exercises)
        
        print(f"  {sheet_name}: {len(workouts)} workouts, {len(exercises)} exercises")
    
    # Generate SQL
    print(f"\nGenerating SQL file: {OUTPUT_PATH}")
    
    sql_lines = [
        "-- Treadmill Training Program Seed Data",
        "-- Migration: 002_seed_programs", 
        "-- Description: Import program data from Excel workbook",
        "",
        "-- ============================================================================",
        "-- PROGRAMS",
        "-- ============================================================================",
        ""
    ]
    
    # Programs
    for prog in all_programs:
        sql_lines.append(
            f"INSERT INTO programs (id, code, name, athlete_type, level, metabolic_category, total_workouts) VALUES "
            f"({prog['id']}, {escape_sql_string(prog['code'])}, {escape_sql_string(prog['name'])}, "
            f"{escape_sql_string(prog['athlete_type'])}, {escape_sql_string(prog['level'])}, "
            f"'{prog['metabolic_category']}', {prog['total_workouts']});"
        )
    
    sql_lines.extend([
        "",
        "-- ============================================================================",
        "-- PROGRAM WORKOUTS",
        "-- ============================================================================",
        ""
    ])
    
    # Workouts
    for workout in all_workouts:
        sql_lines.append(
            f"INSERT INTO program_workouts (id, program_id, workout_number, name) VALUES "
            f"({workout['id']}, {workout['program_id']}, {workout['workout_number']}, "
            f"{escape_sql_string(workout.get('name'))});"
        )
    
    sql_lines.extend([
        "",
        "-- ============================================================================",
        "-- WORKOUT EXERCISES",
        "-- ============================================================================",
        ""
    ])
    
    # Exercises
    for ex in all_exercises:
        sql_lines.append(
            f"INSERT INTO workout_exercises (program_workout_id, sequence, num_runs, incline, "
            f"speed_col1, speed_col2, speed_col3, time_pattern, exercise_type, notes) VALUES "
            f"({ex['program_workout_id']}, {ex['sequence']}, {ex['num_runs']}, "
            f"{format_decimal(ex['incline'])}, {format_decimal(ex['speed_col1'])}, "
            f"{format_decimal(ex['speed_col2'])}, {format_decimal(ex['speed_col3'])}, "
            f"{escape_sql_string(ex['time_pattern'])}, '{ex['exercise_type']}', "
            f"{escape_sql_string(ex['notes'])});"
        )
    
    sql_lines.extend([
        "",
        "-- ============================================================================", 
        "-- PRE-TEST STEPS",
        "-- ============================================================================",
        ""
    ])
    
    # Pre-test steps
    for step in all_pretest_steps:
        sql_lines.append(
            f"INSERT INTO pretest_steps (pretest_type_id, step_number, num_runs, incline, "
            f"speed, time_pattern, gate_instruction) VALUES "
            f"({step['pretest_type_id']}, {step['step_number']}, {step['num_runs']}, "
            f"{format_decimal(step['incline'])}, {format_decimal(step['speed'])}, "
            f"{escape_sql_string(step['time_pattern'])}, {escape_sql_string(step['gate_instruction'])});"
        )
    
    sql_lines.extend([
        "",
        "-- ============================================================================",
        "-- RESET SEQUENCES",
        "-- ============================================================================",
        "",
        f"SELECT setval('programs_id_seq', {len(all_programs)});",
        f"SELECT setval('program_workouts_id_seq', {len(all_workouts)});",
        f"SELECT setval('workout_exercises_id_seq', {len(all_exercises)});",
        f"SELECT setval('pretest_steps_id_seq', {len(all_pretest_steps)});",
        ""
    ])
    
    # Write file
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT_PATH, "w") as f:
        f.write("\n".join(sql_lines))
    
    print(f"\nSummary:")
    print(f"  Programs: {len(all_programs)}")
    print(f"  Workouts: {len(all_workouts)}")
    print(f"  Exercises: {len(all_exercises)}")
    print(f"  Pre-test Steps: {len(all_pretest_steps)}")
    print(f"\nSQL file written to: {OUTPUT_PATH}")


if __name__ == "__main__":
    generate_sql()
