\pset pager off
\timing on

\echo '=== 1) Baseline cardinalities in largeRelationsInsertFile dataset ==='
SELECT 'course_total' AS metric, COUNT(*)::bigint AS value FROM course
UNION ALL
SELECT 'instructor_total', COUNT(*)::bigint FROM instructor
UNION ALL
SELECT 'teaches_total', COUNT(*)::bigint FROM teaches
UNION ALL
SELECT 'course_title_CS_101', COUNT(*)::bigint FROM course WHERE title = 'CS 101'
UNION ALL
SELECT 'instructor_name_Arpit', COUNT(*)::bigint FROM instructor WHERE name = 'Arpit'
UNION ALL
SELECT 'teaches_year_2003', COUNT(*)::bigint FROM teaches WHERE year = 2003;

\echo '=== 2) Equivalence check on existing dataset (should be identical) ==='
WITH original_q AS (
    SELECT c.title, i.ID AS instructor_id, t.ID AS teaches_id
    FROM course AS c
    INNER JOIN teaches AS t ON c.course_id = t.course_id
    INNER JOIN instructor AS i ON i.ID = t.ID
    WHERE c.title = 'CS 101'
      AND i.name = 'Arpit'
      AND t.year = 2003
),
optimized_q AS (
    SELECT c2.title, i2.ID AS instructor_id, t2.ID AS teaches_id
    FROM (
        SELECT course_id, title
        FROM course
        WHERE title = 'CS 101'
    ) AS c2
    INNER JOIN (
        SELECT course_id, ID
        FROM teaches
        WHERE year = 2003
    ) AS t2
      ON c2.course_id = t2.course_id
    INNER JOIN (
        SELECT ID
        FROM instructor
        WHERE name = 'Arpit'
    ) AS i2
      ON i2.ID = t2.ID
),
left_minus_right AS (
    SELECT * FROM original_q
    EXCEPT ALL
    SELECT * FROM optimized_q
),
right_minus_left AS (
    SELECT * FROM optimized_q
    EXCEPT ALL
    SELECT * FROM original_q
)
SELECT
    (SELECT COUNT(*) FROM original_q) AS original_rows,
    (SELECT COUNT(*) FROM optimized_q) AS optimized_rows,
    (SELECT COUNT(*) FROM left_minus_right) AS original_not_in_optimized,
    (SELECT COUNT(*) FROM right_minus_left) AS optimized_not_in_original;

\echo '=== 3) Cost/plan comparison (same semantics; optimizer may normalize both) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.title, i.ID, t.ID
FROM course AS c
INNER JOIN teaches AS t ON c.course_id = t.course_id
INNER JOIN instructor AS i ON i.ID = t.ID
WHERE c.title = 'CS 101'
  AND i.name = 'Arpit'
  AND t.year = 2003;

EXPLAIN (ANALYZE, BUFFERS)
SELECT c2.title, i2.ID, t2.ID
FROM (
    SELECT course_id, title
    FROM course
    WHERE title = 'CS 101'
) AS c2
INNER JOIN (
    SELECT course_id, ID
    FROM teaches
    WHERE year = 2003
) AS t2
  ON c2.course_id = t2.course_id
INNER JOIN (
    SELECT ID
    FROM instructor
    WHERE name = 'Arpit'
) AS i2
  ON i2.ID = t2.ID;

\echo '=== 4) Positive-case test by injecting matching tuple(s), then rechecking equivalence ==='
BEGIN;

-- Add supporting parent rows when needed.
INSERT INTO department(dept_name, building, budget)
SELECT 'Comp. Sci.', 'Taylor', 1000000
WHERE NOT EXISTS (SELECT 1 FROM department WHERE dept_name = 'Comp. Sci.');

INSERT INTO course(course_id, title, dept_name, credits)
VALUES ('CS101X', 'CS 101', 'Comp. Sci.', 4)
ON CONFLICT (course_id) DO NOTHING;

INSERT INTO instructor(ID, name, dept_name, salary)
VALUES ('99998', 'Arpit', 'Comp. Sci.', 90000)
ON CONFLICT (ID) DO NOTHING;

INSERT INTO section(course_id, sec_id, semester, year, building, room_number, time_slot_id)
VALUES ('CS101X', '1', 'Fall', 2003, NULL, NULL, NULL)
ON CONFLICT (course_id, sec_id, semester, year) DO NOTHING;

INSERT INTO teaches(ID, course_id, sec_id, semester, year)
VALUES ('99998', 'CS101X', '1', 'Fall', 2003)
ON CONFLICT (ID, course_id, sec_id, semester, year) DO NOTHING;

WITH original_q AS (
    SELECT c.title, i.ID AS instructor_id, t.ID AS teaches_id
    FROM course AS c
    INNER JOIN teaches AS t ON c.course_id = t.course_id
    INNER JOIN instructor AS i ON i.ID = t.ID
    WHERE c.title = 'CS 101'
      AND i.name = 'Arpit'
      AND t.year = 2003
),
optimized_q AS (
    SELECT c2.title, i2.ID AS instructor_id, t2.ID AS teaches_id
    FROM (
        SELECT course_id, title
        FROM course
        WHERE title = 'CS 101'
    ) AS c2
    INNER JOIN (
        SELECT course_id, ID
        FROM teaches
        WHERE year = 2003
    ) AS t2
      ON c2.course_id = t2.course_id
    INNER JOIN (
        SELECT ID
        FROM instructor
        WHERE name = 'Arpit'
    ) AS i2
      ON i2.ID = t2.ID
),
left_minus_right AS (
    SELECT * FROM original_q
    EXCEPT ALL
    SELECT * FROM optimized_q
),
right_minus_left AS (
    SELECT * FROM optimized_q
    EXCEPT ALL
    SELECT * FROM original_q
)
SELECT
    (SELECT COUNT(*) FROM original_q) AS original_rows_after_inject,
    (SELECT COUNT(*) FROM optimized_q) AS optimized_rows_after_inject,
    (SELECT COUNT(*) FROM left_minus_right) AS original_not_in_optimized_after_inject,
    (SELECT COUNT(*) FROM right_minus_left) AS optimized_not_in_original_after_inject;

ROLLBACK;

\echo '=== 5) Logical-size evidence for why pushdown is better ==='
WITH
course_filtered AS (SELECT * FROM course WHERE title = 'CS 101'),
instructor_filtered AS (SELECT * FROM instructor WHERE name = 'Arpit'),
teaches_filtered AS (SELECT * FROM teaches WHERE year = 2003)
SELECT 'unfiltered_cartesian_product_size' AS metric,
       (SELECT COUNT(*) FROM course) * (SELECT COUNT(*) FROM teaches) * (SELECT COUNT(*) FROM instructor) AS value
UNION ALL
SELECT 'filtered_cartesian_product_size',
       (SELECT COUNT(*) FROM course_filtered) * (SELECT COUNT(*) FROM teaches_filtered) * (SELECT COUNT(*) FROM instructor_filtered)
UNION ALL
SELECT 'course_filtered_rows', (SELECT COUNT(*) FROM course_filtered)
UNION ALL
SELECT 'teaches_filtered_rows', (SELECT COUNT(*) FROM teaches_filtered)
UNION ALL
SELECT 'instructor_filtered_rows', (SELECT COUNT(*) FROM instructor_filtered);
