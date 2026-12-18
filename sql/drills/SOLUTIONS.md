# SQL drill hints

Try each drill for at least 20 minutes before reading these. They're hints rather than full fixes, so the fix and the write-up are still your own.

<details><summary>B1: contacts reached</summary>

What is the grain of the result after the join: one row per contact, or one per send? Which aggregate counts distinct things?
</details>

<details><summary>B2: zero opens missing</summary>

What does a `WHERE` filter on the right-hand table of a `LEFT JOIN` do to the rows where that table is NULL? Where else could the condition go?
</details>

<details><summary>B3: no first name</summary>

What does `NULL = NULL` evaluate to in SQL's three-valued logic?
</details>

<details><summary>B4: campaign revenue too high</summary>

Look at the join between `orders` and `sends`. How many `sends` rows match each order? This is "join fan-out".
</details>

<details><summary>B5: missing orders on 14 December</summary>

`ordered_at` is a `DATETIME2`. What time does the literal `'2026-12-14'` represent?
</details>

<details><summary>B6: open rate is 0</summary>

What type do you get when you divide one integer by another in T-SQL?
</details>

<details><summary>Week 2: Report A vs Report B</summary>

List every difference in definition: which orders are included, how refunds are treated, and whether any join multiplies rows. Then quantify each difference with its own query until the gap is fully explained.
</details>
