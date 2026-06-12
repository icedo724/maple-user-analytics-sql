-- =====================================================================
-- Q2. 진입 주차 코호트별 주간 리텐션 매트릭스
-- ---------------------------------------------------------------------
-- 코호트 정의: 유저의 첫 활동일(exp>0 최초 관측)이 속한 주(월요일 시작)
-- 리텐션 정의: 코호트 주 기준 n주차(week_offset=n)에 1회 이상 활동
-- 기법: MIN() OVER 대체로서의 GROUP BY 첫활동일, 주차 버킷, 조건부 집계 피벗
--
-- [해석 주의 — 좌측 절단(left truncation)]
-- 관측이 2025-11-08에 시작되므로 첫 1~2개 코호트는 "신규 진입"이 아니라
-- 그 이전부터 활동하던 기존 유저가 대부분이다. 신규 진입 코호트로
-- 해석할 수 있는 구간은 11월 넷째 주 이후다.
-- =====================================================================
USE maple_analytics;

WITH first_act AS (
    SELECT user_id,
           MIN(activity_date) AS first_date
    FROM   daily_activity
    WHERE  exp_gained > 0
    GROUP  BY user_id
),
cohorted AS (
    SELECT f.user_id,
           -- 첫 활동일이 속한 주의 월요일
           DATE_SUB(f.first_date, INTERVAL WEEKDAY(f.first_date) DAY) AS cohort_week,
           FLOOR(DATEDIFF(a.activity_date, f.first_date) / 7)         AS week_offset
    FROM   first_act f
    JOIN   daily_activity a
           ON a.user_id = f.user_id AND a.exp_gained > 0
)
SELECT cohort_week,
       COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END)                                   AS cohort_size,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 1 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w1,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 2 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w2,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 3 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w3,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 4 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w4,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 6 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w6,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 8 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w8,
       ROUND(COUNT(DISTINCT CASE WHEN week_offset = 12 THEN user_id END) * 100.0
             / COUNT(DISTINCT CASE WHEN week_offset = 0 THEN user_id END), 1)                       AS w12
FROM   cohorted
GROUP  BY cohort_week
ORDER  BY cohort_week;
