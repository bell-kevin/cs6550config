# Relational Algebra Optimization for the Given Query

## SQL query

```sql
select course.title, instructor.ID, teaches.ID
from course
inner join teaches on course.course_id = teaches.course_id
inner join instructor on instructor.ID = teaches.ID
where course.title = 'CS 101'
  and instructor.name = 'Arpit'
  and teaches.year= '2003';
```

---

## 1) Initial relational algebra expression

Using `c = course`, `t = teaches`, and `i = instructor`:

\[
\pi_{c.title,\ i.ID,\ t.ID}\left(
\sigma_{c.title='CS\ 101'\ \land\ i.name='Arpit'\ \land\ t.year=2003}
\left(
(c \bowtie_{c.course\_id=t.course\_id} t)
\bowtie_{i.ID=t.ID} i
\right)
\right)
\]

Equivalent “canonical” (cross-product + selection + projection) form:

\[
\pi_{c.title,\ i.ID,\ t.ID}\left(
\sigma_{c.course\_id=t.course\_id\ \land\ i.ID=t.ID\ \land\ c.title='CS\ 101'\ \land\ i.name='Arpit'\ \land\ t.year=2003}
(c \times t \times i)
\right)
\]

---

## 2) Rule-based transformations

I use the following standard heuristic optimization rules:

- **Rule 1 (Selection splitting / cascade):**
  \(\sigma_{\theta_1 \land \theta_2}(R) \equiv \sigma_{\theta_1}(\sigma_{\theta_2}(R))\)
- **Rule 2 (Selection commutativity):**
  \(\sigma_{\theta_1}(\sigma_{\theta_2}(R)) \equiv \sigma_{\theta_2}(\sigma_{\theta_1}(R))\)
- **Rule 3 (Push selection below join/product):**
  If predicate uses only attributes of relation \(R\), push it to \(R\) before join.
- **Rule 4 (Join introduction):**
  \(\sigma_{A=B}(R \times S) \equiv R \bowtie_{A=B} S\)
- **Rule 5 (Projection pushdown):**
  Keep only attributes needed for joins, predicates, and final output.

### Step A — Start from canonical form

\[
\pi_{c.title,\ i.ID,\ t.ID}\left(
\sigma_{c.course\_id=t.course\_id\ \land\ i.ID=t.ID\ \land\ c.title='CS\ 101'\ \land\ i.name='Arpit'\ \land\ t.year=2003}
(c \times t \times i)
\right)
\]

### Step B — Apply **Rule 1** (split conjunctive selection)

\[
\pi_{c.title,\ i.ID,\ t.ID}
\Big(
\sigma_{c.course\_id=t.course\_id}
\sigma_{i.ID=t.ID}
\sigma_{c.title='CS\ 101'}
\sigma_{i.name='Arpit'}
\sigma_{t.year=2003}
(c \times t \times i)
\Big)
\]

### Step C — Apply **Rule 2** + **Rule 3** (reorder and push single-relation filters)

Push each local predicate down to its own base relation:

\[
\pi_{c.title,\ i.ID,\ t.ID}
\Big(
\sigma_{c.course\_id=t.course\_id}
\sigma_{i.ID=t.ID}
\big(
(\sigma_{c.title='CS\ 101'}(c))
\times
(\sigma_{t.year=2003}(t))
\times
(\sigma_{i.name='Arpit'}(i))
\big)
\Big)
\]

### Step D — Apply **Rule 4** (convert join predicates to joins)

\[
\pi_{c.title,\ i.ID,\ t.ID}
\Big(
(\sigma_{c.title='CS\ 101'}(c))
\bowtie_{c.course\_id=t.course\_id}
(\sigma_{t.year=2003}(t))
\bowtie_{t.ID=i.ID}
(\sigma_{i.name='Arpit'}(i))
\Big)
\]

### Step E — Apply **Rule 5** (projection pushdown)

Only keep attributes needed downstream:

- from `course`: `course_id`, `title`
- from `teaches`: `course_id`, `ID` (for both join + output), and predicate already applied on `year`
- from `instructor`: `ID` (join + output), predicate already applied on `name`

\[
\pi_{c.title,\ i.ID,\ t.ID}
\Big(
\pi_{course\_id,\ title}(\sigma_{title='CS\ 101'}(course))
\bowtie_{course\_id}
\pi_{course\_id,\ ID}(\sigma_{year=2003}(teaches))
\bowtie_{ID}
\pi_{ID}(\sigma_{name='Arpit'}(instructor))
\Big)
\]

This is equivalent to the original query but more efficient logically.

---

## 3) Why the final expression is more efficient

1. **Early row reduction (selectivity pushdown).**
   Instead of joining all tuples first, we keep only:
   - `course` rows with `title = 'CS 101'`
   - `teaches` rows with `year = 2003`
   - `instructor` rows with `name = 'Arpit'`

2. **Smaller join inputs means fewer comparisons and less memory.**
   Join complexity and temporary result sizes shrink substantially when each input is pre-filtered.

3. **Early column reduction (projection pushdown).**
   Carrying fewer attributes through joins reduces tuple width, I/O, and memory pressure.

4. **Equivalent semantics preserved.**
   All transformations are equivalence rules from relational algebra.

---

## 4) Experimental validation summary (PostgreSQL)

The validation SQL script proves:

- The original SQL and optimized SQL return identical multisets (checked via `EXCEPT ALL` both directions).
- They remain equivalent in a positive-case injection test where matching tuples are temporarily inserted.
- Cardinality evidence shows why pushdown is beneficial.

Run:

```bash
runuser -u postgres -- psql -d cs6550 -v ON_ERROR_STOP=1 -f tests/query_optimization_validation.sql
```
