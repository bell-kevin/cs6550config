# Query Optimization Walkthrough (CS6550)

## Query
```sql
select course.title, instructor.ID, teaches.ID
from course
inner join teaches on course.course_id = teaches.course_id
inner join instructor on instructor.ID = teaches.ID
where course.title = 'CS 101'
  and instructor.name = 'Arpit'
  and teaches.year= '2003';
```

## 1) Initial relational algebra expression

\[
\pi_{course.title,\ instructor.ID,\ teaches.ID}
\left(
\sigma_{course.title='CS\ 101'\ \wedge\ instructor.name='Arpit'\ \wedge\ teaches.year=2003}
\left(
(course\ \bowtie_{course.course\_id=teaches.course\_id}\ teaches)
\ \bowtie_{instructor.ID=teaches.ID}\ instructor
\right)
\right)
\]

## 2) Transformations (with rule numbers)

### Rule 1: Split conjunctive selection into cascaded selections
\[
\sigma_{A\wedge B\wedge C}(R) \equiv \sigma_A(\sigma_B(\sigma_C(R)))
\]

Apply to get three separate filters:
- \(course.title='CS\ 101'\)
- \(instructor.name='Arpit'\)
- \(teaches.year=2003\)

### Rule 2: Push selections down below joins when predicate uses attributes of one relation
\[
\sigma_\theta(R\bowtie S) \equiv (\sigma_\theta(R))\bowtie S\quad\text{if }\theta\text{ only references }R
\]

Move each filter to its base table:
\[
\pi_{course.title,\ instructor.ID,\ teaches.ID}
\left(
(\sigma_{course.title='CS\ 101'}(course))
\bowtie_{course.course\_id=teaches.course\_id}
(\sigma_{teaches.year=2003}(teaches))
\bowtie_{instructor.ID=teaches.ID}
(\sigma_{instructor.name='Arpit'}(instructor))
\right)
\]

### Rule 3: Push projections down to remove unused columns early
\[
\pi_L(R\bowtie S) \equiv \pi_L(\pi_{L_R}(R)\bowtie\pi_{L_S}(S))
\]
(keeping join attributes and final output attributes)

- From `course`, keep only \((course\_id, title)\)
- From `teaches`, keep only \((course\_id, ID)\) after filtering year
- From `instructor`, keep only \((ID)\) after filtering name

Final optimized algebra:
\[
\pi_{title,\ instructor.ID,\ teaches.ID}
\left(
\pi_{course\_id,title}(\sigma_{title='CS\ 101'}(course))
\bowtie_{course\_id}
\pi_{course\_id,ID}(\sigma_{year=2003}(teaches))
\bowtie_{ID}
\pi_{ID}(\sigma_{name='Arpit'}(instructor))
\right)
\]

## 3) Why this is more efficient

- **Fewer rows in joins:** selection pushdown shrinks each relation before join work starts.
- **Narrower tuples:** projection pushdown removes irrelevant columns, reducing memory and I/O during join processing.
- **Lower intermediate-result cost:** both of the above reduce the size of temporary/joined relations.
- **Equivalent answer:** the testing script (`testing/query_equivalence_test.sql`) verifies bidirectional set equivalence using `EXCEPT` both ways.

## 4) PostgreSQL testing steps used

1. Start PostgreSQL and create `cs6550` database.
2. Load schema and sample data from `DDL.sql` and `smallRelationsInsertFile.sql`.
3. Insert deterministic fixture rows for `title='CS 101'`, `name='Arpit'`, and `year=2003`.
4. Run equivalence checks and `EXPLAIN (ANALYZE, BUFFERS)` for both query forms.
