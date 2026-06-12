-- =====================================================================
-- Q4. 이탈 정의와 레벨 구간별 잔존
-- ---------------------------------------------------------------------
-- 이탈 정의: 마지막 활동일 이후 관측 종료(2026-03-14)까지 21일 이상 무활동
--
-- [해석 주의 — 우측 절단(right censoring)]
-- 관측 종료 직전 3주 내에 첫 활동한 유저는 이탈 여부를 판정할 수 없다.
-- 판정 가능 모집단 = 첫 활동일이 (종료일 - 21일) 이전인 유저로 제한한다.
--
-- 기법: 집계 + 날짜 경계 처리, 조건부 비율, 잔존 곡선(주차별 활동 유지율)
-- =====================================================================
USE maple_analytics;

SET @obs_end = '2026-03-14';

-- (a) 레벨 구간별 이탈률
WITH life AS (
    SELECT a.user_id,
           MIN(a.activity_date) AS first_date,
           MAX(a.activity_date) AS last_date
    FROM   daily_activity a
    WHERE  a.exp_gained > 0
    GROUP  BY a.user_id
)
SELECT u.level_segment,
       COUNT(*)                                                          AS judgeable_users,
       SUM(DATEDIFF(@obs_end, l.last_date) >= 21)                        AS churned,
       ROUND(SUM(DATEDIFF(@obs_end, l.last_date) >= 21) * 100.0 / COUNT(*), 1) AS churn_pct,
       ROUND(AVG(DATEDIFF(l.last_date, l.first_date)), 1)                AS avg_active_span_days
FROM   life l
JOIN   users u USING (user_id)
WHERE  l.first_date <= DATE_SUB(@obs_end, INTERVAL 21 DAY)   -- 판정 가능 유저만
GROUP  BY u.level_segment
ORDER  BY u.level_segment;

-- (b) 잔존 곡선: 첫 활동 후 n주차에도 활동 중인 유저 비율 (레벨 구간별)
WITH life AS (
    SELECT a.user_id,
           MIN(a.activity_date) AS first_date,
           MAX(a.activity_date) AS last_date
    FROM   daily_activity a
    WHERE  a.exp_gained > 0
    GROUP  BY a.user_id
),
base AS (                                       -- 12주 이상 관측 가능한 유저로 제한
    SELECT l.user_id, u.level_segment,
           FLOOR(DATEDIFF(l.last_date, l.first_date) / 7) AS active_weeks
    FROM   life l
    JOIN   users u USING (user_id)
    WHERE  l.first_date <= DATE_SUB(@obs_end, INTERVAL 84 DAY)
)
SELECT level_segment,
       COUNT(*)                                              AS users,
       ROUND(SUM(active_weeks >= 1)  * 100.0 / COUNT(*), 1)  AS surv_w1,
       ROUND(SUM(active_weeks >= 2)  * 100.0 / COUNT(*), 1)  AS surv_w2,
       ROUND(SUM(active_weeks >= 4)  * 100.0 / COUNT(*), 1)  AS surv_w4,
       ROUND(SUM(active_weeks >= 8)  * 100.0 / COUNT(*), 1)  AS surv_w8,
       ROUND(SUM(active_weeks >= 12) * 100.0 / COUNT(*), 1)  AS surv_w12
FROM   base
GROUP  BY level_segment
ORDER  BY level_segment;
