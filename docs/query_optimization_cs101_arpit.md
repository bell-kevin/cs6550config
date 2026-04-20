# Query Optimization Walkthrough (CS 6550 Big Database)

## Given SQL query

```sql
SELECT course.title, instructor.ID, teaches.ID
FROM course
INNER JOIN teaches ON course.course_id = teaches.course_id
INNER JOIN instructor ON instructor.ID = teaches.ID
WHERE course.title = 'CS 101'
  AND instructor.name = 'Arpit'
  AND teaches.year = '2003';
```

---

## 1) Initial relational algebra expression

Let:
- `C = course`
- `T = teaches`
- `I = instructor`

A direct translation is:

$$
\pi_{C.title, I.ID, T.ID}
\left(
\sigma_{C.title='CS\ 101'\ \land\ I.name='Arpit'\ \land\ T.year=2003}
\left(
(C \bowtie_{C.course\_id = T.course\_id} T)
\bowtie_{I.ID = T.ID} I
\right)
\right)
$$

---

## 2) Transformations to a more efficient equivalent query

### Rule 1 — Cascade of selections
Split a conjunctive selection into a sequence of selections:

$$
\sigma_{a \land b \land c}(R) \equiv \sigma_a(\sigma_b(\sigma_c(R)))
$$

So:

$$
\pi_{C.title, I.ID, T.ID}
\left(
\sigma_{C.title='CS\ 101'}
\sigma_{I.name='Arpit'}
\sigma_{T.year=2003}
\left(
(C \bowtie_{C.course\_id = T.course\_id} T)
\bowtie_{I.ID = T.ID} I
\right)
\right)
$$

### Rule 2 — Push selections through joins
If a selection predicate uses only attributes from one relation, push it down before joins:

$$
\sigma_{\theta_C}(C \bowtie T) \equiv (\sigma_{\theta_C}(C)) \bowtie T
$$

Applying to each predicate:

$$
\pi_{C.title, I.ID, T.ID}
\left(
\left(\sigma_{C.title='CS\ 101'}(C) \bowtie_{C.course\_id=T.course\_id} \sigma_{T.year=2003}(T)\right)
\bowtie_{I.ID=T.ID}
\sigma_{I.name='Arpit'}(I)
\right)
$$

### Rule 3 — Push projections down (while preserving join attrs)
Keep only attributes needed for joins, selections, and final output:

- From `course`: need `course_id`, `title`
- From `teaches`: need `course_id`, `ID`, `year`
- From `instructor`: need `ID`, `name`

Thus:

$$
\pi_{title, I.ID, T.ID}
\Big(
(\pi_{course\_id,title}(\sigma_{title='CS\ 101'}(C))
\bowtie_{course\_id = T.course\_id}
\pi_{course\_id,ID}(\sigma_{year=2003}(T)))
\bowtie_{I.ID = T.ID}
\pi_{ID}(\sigma_{name='Arpit'}(I))
\Big)
$$

(Equivalent if we retain `name`/`year` before projection and drop them after selection.)

### Rule 4 — Join reordering (commutativity/associativity)
Join the smallest filtered relations first. Here both `course(title='CS 101')` and `instructor(name='Arpit')` are highly selective. A useful order is:

$$
\big(\sigma_{T.year=2003}(T) \bowtie_{T.ID=I.ID} \sigma_{I.name='Arpit'}(I)\big)
\bowtie_{T.course\_id=C.course\_id}
\sigma_{C.title='CS\ 101'}(C)
$$

This can reduce intermediate tuples before the final join.

---

## 3) Optimized equivalent SQL

```sql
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
```

---

## 4) Why this is more efficient

1. **Selection pushdown reduces cardinality early**: each base table is filtered before join processing.
2. **Projection pushdown reduces tuple width**: fewer columns are carried through joins, lowering memory and I/O.
3. **Smaller intermediate results**: the most selective predicates (`title`, `name`, `year`) are applied first.
4. **Better join planning opportunities**: optimizer can join tiny filtered subsets first and avoid expensive broad joins.

In PostgreSQL specifically, the optimizer often applies these transformations automatically. Even then, writing the optimized form makes the logical intent explicit and can help in systems with weaker optimizers or constrained planning.
