-- =====================================================================
-- Q1. 고레벨 유저의 DAU / 롤링 WAU / 스티키니스 추이
-- ---------------------------------------------------------------------
-- 활동 정의: 해당 일자 exp_gained > 0
--   (관측은 됐지만 사냥하지 않은 날(exp=0)은 비활동으로 본다)
-- 기법: 조건부 집계, 자기조인 롤링 윈도우, AVG() OVER 이동평균
-- =====================================================================
USE maple_analytics;

WITH dau AS (                                   -- 일별 활동 유저 수
    SELECT activity_date,
           COUNT(*) AS dau                       -- (user_id, date)가 PK라 COUNT(*)로 충분
    FROM   daily_activity
    WHERE  exp_gained > 0
    GROUP  BY activity_date
),
dates AS (                                       -- 날짜 스파인
    SELECT DISTINCT activity_date FROM daily_activity
),
wau AS (                                         -- 해당 일 포함 직전 7일간 1회 이상 활동 (롤링 WAU)
    SELECT d.activity_date,
           COUNT(DISTINCT a.user_id) AS wau
    FROM   dates d
    JOIN   daily_activity a
           ON  a.activity_date BETWEEN d.activity_date - INTERVAL 6 DAY
                                   AND d.activity_date
           AND a.exp_gained > 0
    GROUP  BY d.activity_date
)
SELECT d.activity_date,
       d.dau,
       ROUND(AVG(d.dau) OVER (ORDER BY d.activity_date
                              ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)) AS dau_ma7,
       w.wau,
       ROUND(d.dau / w.wau * 100, 1) AS stickiness_pct   -- DAU/WAU
FROM   dau d
JOIN   wau w USING (activity_date)
WHERE  d.activity_date >= '2025-11-14'           -- 롤링 윈도우가 완전한 구간만
ORDER  BY d.activity_date;
