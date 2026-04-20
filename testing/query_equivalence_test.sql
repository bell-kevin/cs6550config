\set ON_ERROR_STOP on

-- Ensure deterministic test fixtures for this query.
DELETE FROM teaches WHERE id = '99999' AND course_id = 'CS101X' AND year = 2003;
DELETE FROM section WHERE course_id = 'CS101X' AND sec_id = '1' AND semester = 'Fall' AND year = 2003;
DELETE FROM instructor WHERE id = '99999';
DELETE FROM course WHERE course_id = 'CS101X';

INSERT INTO course(course_id, title, dept_name, credits)
VALUES ('CS101X', 'CS 101', 'Comp. Sci.', 4);

INSERT INTO instructor(id, name, dept_name, salary)
VALUES ('99999', 'Arpit', 'Comp. Sci.', 70000);

INSERT INTO section(course_id, sec_id, semester, year, building, room_number, time_slot_id)
SELECT 'CS101X', '1', 'Fall', 2003, c.building, c.room_number, 'A'
FROM classroom c
ORDER BY c.building, c.room_number
LIMIT 1;

INSERT INTO teaches(id, course_id, sec_id, semester, year)
VALUES ('99999', 'CS101X', '1', 'Fall', 2003);

-- Original query from prompt.
WITH original_query AS (
  SELECT course.title, instructor.id AS instructor_id, teaches.id AS teaches_id
  FROM course
  INNER JOIN teaches ON course.course_id = teaches.course_id
  INNER JOIN instructor ON instructor.id = teaches.id
  WHERE course.title = 'CS 101'
    AND instructor.name = 'Arpit'
    AND teaches.year = '2003'
),
optimized_query AS (
  SELECT c.title, i.id AS instructor_id, t.id AS teaches_id
  FROM (
    SELECT course_id, title
    FROM course
    WHERE title = 'CS 101'
  ) AS c
  INNER JOIN (
    SELECT course_id, id
    FROM teaches
    WHERE year = 2003
  ) AS t ON c.course_id = t.course_id
  INNER JOIN (
    SELECT id
    FROM instructor
    WHERE name = 'Arpit'
  ) AS i ON i.id = t.id
)
SELECT 'original_minus_optimized' AS check_name, COUNT(*) AS diff_count
FROM (
  SELECT * FROM original_query
  EXCEPT
  SELECT * FROM optimized_query
) d
UNION ALL
SELECT 'optimized_minus_original' AS check_name, COUNT(*) AS diff_count
FROM (
  SELECT * FROM optimized_query
  EXCEPT
  SELECT * FROM original_query
) d;

-- Show the actual result row(s).
SELECT course.title, instructor.id, teaches.id
FROM course
INNER JOIN teaches ON course.course_id = teaches.course_id
INNER JOIN instructor ON instructor.id = teaches.id
WHERE course.title = 'CS 101'
  AND instructor.name = 'Arpit'
  AND teaches.year = '2003';

-- Inspect execution plans.
EXPLAIN (ANALYZE, BUFFERS)
SELECT course.title, instructor.id, teaches.id
FROM course
INNER JOIN teaches ON course.course_id = teaches.course_id
INNER JOIN instructor ON instructor.id = teaches.id
WHERE course.title = 'CS 101'
  AND instructor.name = 'Arpit'
  AND teaches.year = '2003';

EXPLAIN (ANALYZE, BUFFERS)
SELECT c.title, i.id, t.id
FROM (
  SELECT course_id, title
  FROM course
  WHERE title = 'CS 101'
) AS c
INNER JOIN (
  SELECT course_id, id
  FROM teaches
  WHERE year = 2003
) AS t ON c.course_id = t.course_id
INNER JOIN (
  SELECT id
  FROM instructor
  WHERE name = 'Arpit'
) AS i ON i.id = t.id;
