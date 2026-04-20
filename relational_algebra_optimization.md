# Query Optimization Walkthrough (CS6550)

## Query
```sql
select course.title, instructor.ID, teaches.ID
from course
inner join teaches on course.course_id = teaches.course_id
inner join instructor on instructor.ID = teaches.ID
where course.title = 'CS 101'
  and instructor.name = 'Arpit'
  and teaches.year = '2003';
```

## 1) Initial relational algebra expression

I rewrote the expression in plain-text relational algebra notation so it renders cleanly in any Markdown preview:

```text
π_{course.title, instructor.ID, teaches.ID}
  (
    σ_{course.title='CS 101' AND instructor.name='Arpit' AND teaches.year=2003}
      (
        (course ⋈_{course.course_id=teaches.course_id} teaches)
          ⋈_{instructor.ID=teaches.ID} instructor
      )
  )
```

## 2) Transformations (with rule numbers)

### Rule 1: Split conjunctive selections (selection cascade)

```text
σ_{A AND B AND C}(R)  ≡  σ_A(σ_B(σ_C(R)))
```

Apply this to split the three predicates:
- `course.title = 'CS 101'`
- `instructor.name = 'Arpit'`
- `teaches.year = 2003`

### Rule 2: Push selections below joins (selection pushdown)

```text
σ_θ(R ⋈ S)  ≡  (σ_θ(R)) ⋈ S      if θ only references attributes of R
```

Push each filter to its base relation:

```text
π_{course.title, instructor.ID, teaches.ID}
  (
    (σ_{course.title='CS 101'}(course))
      ⋈_{course.course_id=teaches.course_id}
    (σ_{teaches.year=2003}(teaches))
      ⋈_{instructor.ID=teaches.ID}
    (σ_{instructor.name='Arpit'}(instructor))
  )
```

### Rule 3: Push projections down (projection pushdown)

```text
π_L(R ⋈ S)  ≡  π_L( π_{L_R}(R) ⋈ π_{L_S}(S) )
```

Keep only required attributes early:
- `course`: `(course_id, title)`
- `teaches`: `(course_id, ID)` after `year` filter
- `instructor`: `(ID)` after `name` filter

Final optimized equivalent algebra:

```text
π_{title, instructor.ID, teaches.ID}
  (
    π_{course_id, title}(σ_{title='CS 101'}(course))
      ⋈_{course_id}
    π_{course_id, ID}(σ_{year=2003}(teaches))
      ⋈_{ID}
    π_{ID}(σ_{name='Arpit'}(instructor))
  )
```

## 3) Why this final expression is more efficient

- **Fewer rows before joins:** selections are applied first, so join input cardinality is much smaller.
- **Smaller tuples during execution:** projection pushdown removes unnecessary columns early, reducing memory and I/O.
- **Lower intermediate-result cost:** smaller row counts + narrower rows produce cheaper join processing.
- **Same semantics:** `testing/query_equivalence_test.sql` verifies equivalence both ways with `EXCEPT`.

## 4) PostgreSQL testing steps used

1. Start PostgreSQL and create the `cs6550` database.
2. Load schema and sample data from `DDL.sql` and `smallRelationsInsertFile.sql`.
3. Insert deterministic fixtures for `title='CS 101'`, `name='Arpit'`, and `year=2003`.
4. Run equivalence checks and `EXPLAIN (ANALYZE, BUFFERS)` for original and optimized SQL forms.
