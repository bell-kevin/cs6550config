# Instructor Average Salary by Department (SQL + MapReduce)

## SQL query
```sql
SELECT dept_name, AVG(salary)
FROM instructor
GROUP BY dept_name;
```

## MapReduce formulation

### Map operation
Input row shape from `instructor`: `(ID, name, dept_name, salary)`.

Emit one key-value pair per row:
- **Key:** `dept_name`
- **Value:** `(salary, 1)`

Pseudo-code:
```text
map(instructor_row):
  emit(instructor_row.dept_name, (instructor_row.salary, 1))
```

### Reduce operation
Input per key: `dept_name -> list[(salary_i, 1)]`

Aggregate and compute the average:
```text
reduce(dept_name, values):
  total_salary = sum(salary_i for (salary_i, cnt_i) in values)
  total_count  = sum(cnt_i for (salary_i, cnt_i) in values)
  emit(dept_name, total_salary / total_count)
```

## PostgreSQL implementation of map/reduce style plan
```sql
WITH mapped AS (
  SELECT dept_name, salary::numeric AS salary_value, 1 AS salary_count
  FROM instructor
)
SELECT dept_name, SUM(salary_value) / SUM(salary_count) AS avg_salary
FROM mapped
GROUP BY dept_name
ORDER BY dept_name;
```

## Reproducible test command
```bash
./scripts/test_instructor_avg_salary.sh
```
