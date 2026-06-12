-- =====================================================================
-- Q3. 이벤트가 "잠든 유저"를 깨웠는가 — 복귀 유저 분석
-- ---------------------------------------------------------------------
-- 복귀 정의: 직전 활동일로부터 15일 이상 공백 후 다시 활동
--   (14일 초과 비활성 → 휴면으로 간주)
-- 기법: LAG() 윈도우로 유저별 활동 간격(gap) 계산, 주차 집계,
--       이벤트 기간 레이블링(BETWEEN 조인)
-- =====================================================================
USE maple_analytics;

WITH gaps AS (
    SELECT user_id,
           activity_date,
           DATEDIFF(
               activity_date,
               LAG(activity_date) OVER (PARTITION BY user_id ORDER BY activity_date)
           ) AS gap_days
    FROM   daily_activity
    WHERE  exp_gained > 0
),
returns AS (                                  -- 휴면(15일+) 후 복귀한 날
    SELECT user_id, activity_date AS return_date, gap_days
    FROM   gaps
    WHERE  gap_days >= 15
)
SELECT DATE_SUB(r.return_date, INTERVAL WEEKDAY(r.return_date) DAY) AS return_week,
       COUNT(*)                                                     AS returned_users,
       ROUND(AVG(r.gap_days), 1)                                    AS avg_gap_days,
       -- 해당 주에 걸친 이벤트 표시 (없으면 NULL)
       GROUP_CONCAT(DISTINCT e.event_name ORDER BY e.event_name SEPARATOR ', ') AS overlapping_events
FROM   returns r
LEFT   JOIN events e
       ON DATE_SUB(r.return_date, INTERVAL WEEKDAY(r.return_date) DAY) <= e.end_date
      AND DATE_ADD(DATE_SUB(r.return_date, INTERVAL WEEKDAY(r.return_date) DAY), INTERVAL 6 DAY) >= e.start_date
GROUP  BY return_week
ORDER  BY return_week;
