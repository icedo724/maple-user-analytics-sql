-- =====================================================================
-- Q5. 레벨 구간 × 요일 활동 패턴, 경험치 분포의 집중도
-- ---------------------------------------------------------------------
-- 기법: WITH ROLLUP 소계, PERCENT_RANK()로 백분위 직접 산출
--       (MySQL에는 PERCENTILE_CONT가 없어 윈도우 함수로 구현),
--       NTILE(100)으로 상위 1% 유저의 기여도 계산
-- =====================================================================
USE maple_analytics;

-- (a) 레벨 구간 × 요일 평균 경험치 (단위: 10억, ROLLUP으로 전체 소계 포함)
SELECT COALESCE(u.level_segment, '전체')                AS level_segment,
       COALESCE(d.dow_name, '전체')                     AS dow,
       ROUND(AVG(d.exp_gained) / 1e9, 2)                AS avg_exp_bil,
       COUNT(*)                                         AS n_user_days
FROM (
    SELECT user_id, exp_gained,
           WEEKDAY(activity_date)                        AS dow_idx,
           ELT(WEEKDAY(activity_date) + 1,
               '1.월','2.화','3.수','4.목','5.금','6.토','7.일') AS dow_name
    FROM   daily_activity
    WHERE  exp_gained > 0
) d
JOIN   users u USING (user_id)
GROUP  BY u.level_segment, d.dow_name WITH ROLLUP
ORDER  BY level_segment, dow;

-- (b) 일별 획득 경험치 분포 백분위 (P50/P90/P99)
--     PERCENT_RANK는 0~1 누적 순위 → 각 백분위 이상이 되는 최솟값을 취한다
WITH ranked AS (
    SELECT exp_gained,
           PERCENT_RANK() OVER (ORDER BY exp_gained) AS pr
    FROM   daily_activity
    WHERE  exp_gained > 0
)
SELECT ROUND(MIN(CASE WHEN pr >= 0.50 THEN exp_gained END) / 1e9, 2) AS p50_bil,
       ROUND(MIN(CASE WHEN pr >= 0.90 THEN exp_gained END) / 1e9, 2) AS p90_bil,
       ROUND(MIN(CASE WHEN pr >= 0.99 THEN exp_gained END) / 1e9, 2) AS p99_bil,
       ROUND(MAX(exp_gained) / 1e9, 2)                               AS max_bil
FROM   ranked;

-- (c) 유저별 총 경험치 기준 상위 1%가 전체에서 차지하는 비중
WITH totals AS (
    SELECT user_id,
           SUM(exp_gained)                                AS total_exp,
           NTILE(100) OVER (ORDER BY SUM(exp_gained) DESC) AS pct_bucket
    FROM   daily_activity
    WHERE  exp_gained > 0
    GROUP  BY user_id
)
SELECT ROUND(SUM(CASE WHEN pct_bucket = 1 THEN total_exp END) * 100.0 / SUM(total_exp), 1)  AS top1pct_share,
       ROUND(SUM(CASE WHEN pct_bucket <= 10 THEN total_exp END) * 100.0 / SUM(total_exp), 1) AS top10pct_share,
       COUNT(*)                                                                              AS users
FROM   totals;
