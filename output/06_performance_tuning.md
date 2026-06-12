# 06_performance_tuning.sql 실행 결과

## 문장 1 — `USE maple_analytics…` (0.00s, 결과 없음)

## 문장 2 — `EXPLAIN ANALYZE…` (12.05s, 1행)

| EXPLAIN |
|---|
| -> Table scan on <temporary>  (actual time=12044..12044 rows=31 loops=1)
    -> Aggregate using temporary table  (actual time=12044..12044 rows=31 loops=1)
        -> Filter: ((daily_activity.activity_date between '2026-02-12' and '2026-03-14') and (daily_activity.exp_gained > 0))  (cost=1.24e+6 rows=444337) (actual time=3.99..11524 rows=2.24e+6 loops=1)
            -> Table scan on daily_activity  (cost=1.24e+6 rows=12e+6) (actual time=3.96..8555 rows=12e+6 loops=1)
 |

## 문장 3 — `CREATE INDEX idx_da_date_exp ON daily_activity (activity_date, exp_gained)…` (21.57s, 결과 없음)

## 문장 4 — `EXPLAIN ANALYZE…` (1.61s, 1행)

| EXPLAIN |
|---|
| -> Group aggregate: count(0)  (cost=1.35e+6 rows=14371) (actual time=52.7..1608 rows=31 loops=1)
    -> Filter: ((daily_activity.activity_date between '2026-02-12' and '2026-03-14') and (daily_activity.exp_gained > 0))  (cost=1.16e+6 rows=1.92e+6) (actual time=0.718..1529 rows=2.24e+6 loops=1)
        -> Covering index range scan on daily_activity using idx_da_date_exp over ('2026-02-12' <= activity_date <= '2026-03-14' AND 0 < exp_gained)  (cost=1.16e+6 rows=5.75e+6) (actual time=0.715..740 rows=2.93e+6 loops=1)
 |

## 문장 5 — `EXPLAIN ANALYZE…` (0.08s, 1행)

| EXPLAIN |
|---|
| -> Group aggregate: sum(daily_activity.exp_gained)  (cost=79839 rows=85433) (actual time=3.13..77.2 rows=1000 loops=1)
    -> Filter: (daily_activity.user_id between 1 and 1000)  (cost=53328 rows=265106) (actual time=3.09..70.3 rows=118634 loops=1)
        -> Index range scan on daily_activity using PRIMARY over (1 <= user_id <= 1000)  (cost=53328 rows=265106) (actual time=3.09..64.4 rows=118634 loops=1)
 |
