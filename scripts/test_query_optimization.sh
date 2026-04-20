#!/usr/bin/env bash
set -euo pipefail

DB_NAME="cs6550_opt"
TMP_DIR="/tmp/cs6550_opt"
mkdir -p "$TMP_DIR"

pg_ctlcluster 16 main start >/dev/null 2>&1 || true

su postgres -c "dropdb --if-exists ${DB_NAME}" >/dev/null
su postgres -c "createdb ${DB_NAME}" >/dev/null

su postgres -c "psql -d ${DB_NAME} -v ON_ERROR_STOP=1 -f /workspace/cs6550config/DDL.sql" >/dev/null
su postgres -c "psql -d ${DB_NAME} -v ON_ERROR_STOP=1 -f /workspace/cs6550config/largeRelationsInsertFile.sql" >/dev/null

cat > "$TMP_DIR/setup_target_rows.sql" <<'SQL'
INSERT INTO course (course_id, title, dept_name, credits)
VALUES ('CS101X', 'CS 101', 'Comp. Sci.', 4)
ON CONFLICT (course_id) DO NOTHING;

INSERT INTO instructor (id, name, dept_name, salary)
VALUES ('77777', 'Arpit', 'Comp. Sci.', 90000)
ON CONFLICT (id) DO NOTHING;

INSERT INTO section (course_id, sec_id, semester, year, building, room_number, time_slot_id)
VALUES ('CS101X', '1', 'Fall', 2003, 'Lamberton', '134', 'A')
ON CONFLICT (course_id, sec_id, semester, year) DO NOTHING;

INSERT INTO teaches (id, course_id, sec_id, semester, year)
VALUES ('77777', 'CS101X', '1', 'Fall', 2003)
ON CONFLICT (id, course_id, sec_id, semester, year) DO NOTHING;

INSERT INTO section (course_id, sec_id, semester, year, building, room_number, time_slot_id)
VALUES ('CS101X', '1', 'Fall', 2004, 'Lamberton', '134', 'A')
ON CONFLICT (course_id, sec_id, semester, year) DO NOTHING;

INSERT INTO teaches (id, course_id, sec_id, semester, year)
VALUES ('77777', 'CS101X', '1', 'Fall', 2004)
ON CONFLICT (id, course_id, sec_id, semester, year) DO NOTHING;
SQL
su postgres -c "psql -d ${DB_NAME} -v ON_ERROR_STOP=1 -f $TMP_DIR/setup_target_rows.sql" >/dev/null

cat > "$TMP_DIR/indexes.sql" <<'SQL'
CREATE INDEX IF NOT EXISTS idx_course_title ON course(title);
CREATE INDEX IF NOT EXISTS idx_instructor_name ON instructor(name);
CREATE INDEX IF NOT EXISTS idx_teaches_year ON teaches(year);
ANALYZE;
SQL
su postgres -c "psql -d ${DB_NAME} -v ON_ERROR_STOP=1 -f $TMP_DIR/indexes.sql" >/dev/null

cat > "$TMP_DIR/run_checks.sql" <<'SQL'
\timing on
WITH original_q AS (
  SELECT course.title, instructor.ID, teaches.ID
  FROM course
  INNER JOIN teaches ON course.course_id = teaches.course_id
  INNER JOIN instructor ON instructor.ID = teaches.ID
  WHERE course.title = 'CS 101'
    AND instructor.name = 'Arpit'
    AND teaches.year = '2003'
),
optimized_q AS (
  SELECT c.title, i.id, t.id
  FROM (
    SELECT course_id, title
    FROM course
    WHERE title = 'CS 101'
  ) AS c
  JOIN (
    SELECT course_id, id
    FROM teaches
    WHERE year = 2003
  ) AS t
    ON c.course_id = t.course_id
  JOIN (
    SELECT id
    FROM instructor
    WHERE name = 'Arpit'
  ) AS i
    ON i.id = t.id
)
SELECT 'original_minus_optimized' AS check_name, COUNT(*) AS diff_count
FROM (
  SELECT * FROM original_q
  EXCEPT
  SELECT * FROM optimized_q
) d
UNION ALL
SELECT 'optimized_minus_original' AS check_name, COUNT(*) AS diff_count
FROM (
  SELECT * FROM optimized_q
  EXCEPT
  SELECT * FROM original_q
) d;

SELECT * FROM (
  SELECT course.title, instructor.ID, teaches.ID
  FROM course
  INNER JOIN teaches ON course.course_id = teaches.course_id
  INNER JOIN instructor ON instructor.ID = teaches.ID
  WHERE course.title = 'CS 101'
    AND instructor.name = 'Arpit'
    AND teaches.year = '2003'
) s
ORDER BY 1,2,3;

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT course.title, instructor.ID, teaches.ID
FROM course
INNER JOIN teaches ON course.course_id = teaches.course_id
INNER JOIN instructor ON instructor.ID = teaches.ID
WHERE course.title = 'CS 101'
  AND instructor.name = 'Arpit'
  AND teaches.year = '2003';

EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT c.title, i.id, t.id
FROM (
  SELECT course_id, title
  FROM course
  WHERE title = 'CS 101'
) AS c
JOIN (
  SELECT course_id, id
  FROM teaches
  WHERE year = 2003
) AS t
  ON c.course_id = t.course_id
JOIN (
  SELECT id
  FROM instructor
  WHERE name = 'Arpit'
) AS i
  ON i.id = t.id;
SQL
su postgres -c "psql -d ${DB_NAME} -v ON_ERROR_STOP=1 -f $TMP_DIR/run_checks.sql"
