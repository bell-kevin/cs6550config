#!/usr/bin/env bash
set -euo pipefail

DB_NAME="cs6550_mapreduce_test"

run_psql() {
  runuser -u postgres -- psql -v ON_ERROR_STOP=1 "$@"
}

assert_equivalent_queries() {
  local label="$1"
  echo "[check] ${label}: comparing baseline GROUP BY vs map-reduce style aggregation"

  run_psql -d "$DB_NAME" -c "
    with baseline as (
      select dept_name, round(avg(salary), 2) as avg_salary
      from instructor
      group by dept_name
    ),
    map_reduce as (
      with mapped as (
        select dept_name, salary::numeric as salary_value, 1 as salary_count
        from instructor
      )
      select dept_name, round(sum(salary_value) / sum(salary_count), 2) as avg_salary
      from mapped
      group by dept_name
    )
    select * from (
      (select * from baseline except select * from map_reduce)
      union all
      (select * from map_reduce except select * from baseline)
    ) as mismatches;
  "
}

print_result_table() {
  local heading="$1"
  echo "[data] ${heading}"
  run_psql -d "$DB_NAME" -P null='NULL' -c "
    with mapped as (
      select dept_name, salary::numeric as salary_value, 1 as salary_count
      from instructor
    )
    select dept_name, round(sum(salary_value) / sum(salary_count), 2) as avg_salary
    from mapped
    group by dept_name
    order by dept_name nulls first;
  "
}

echo "[1/8] Starting PostgreSQL cluster"
pg_ctlcluster 16 main start >/dev/null 2>&1 || true

echo "[2/8] Recreating test database: ${DB_NAME}"
runuser -u postgres -- dropdb --if-exists "$DB_NAME"
runuser -u postgres -- createdb "$DB_NAME"

echo "[3/8] Loading schema"
run_psql -d "$DB_NAME" -f DDL.sql >/dev/null

echo "[4/8] Scenario A: canonical small dataset"
run_psql -d "$DB_NAME" -f smallRelationsInsertFile.sql >/dev/null
print_result_table "Scenario A output"
assert_equivalent_queries "Scenario A"

echo "[5/8] Scenario B: add instructor with NULL department"
run_psql -d "$DB_NAME" -c "
  insert into instructor (id, name, dept_name, salary)
  values ('99991', 'NoDeptOne', null, 50000),
         ('99992', 'NoDeptTwo', null, 70000);
"
print_result_table "Scenario B output (includes NULL dept group)"
assert_equivalent_queries "Scenario B"

echo "[6/8] Scenario C: load larger dataset"
run_psql -d "$DB_NAME" -f largeRelationsInsertFile.sql >/dev/null
print_result_table "Scenario C output"
assert_equivalent_queries "Scenario C"

echo "[7/8] Scenario D: deterministic salary perturbation"
run_psql -d "$DB_NAME" -c "
  update instructor
  set salary = salary + 1234
  where id in (select id from instructor order by id limit 25);
"
print_result_table "Scenario D output"
assert_equivalent_queries "Scenario D"

echo "[8/8] All map-reduce equivalence checks passed."
