-- =====================================================================
-- Q6. 1,200만 행에서의 쿼리 성능 — 인덱스 설계 전후 비교
-- ---------------------------------------------------------------------
-- daily_activity의 PK는 (user_id, activity_date)다.
-- 따라서 user_id 선두 조건이 없는 "날짜 범위" 쿼리는 클러스터드
-- 인덱스를 타지 못하고 풀스캔한다. 보조 인덱스 추가 전후를
-- EXPLAIN ANALYZE로 비교한다. (실측 수치는 README 참고)
-- =====================================================================
USE maple_analytics;

-- (1) 대상 쿼리: 헤이스트 기간의 일별 활동 유저 수
--     인덱스 추가 전 — 풀 테이블 스캔 예상
EXPLAIN ANALYZE
SELECT activity_date, COUNT(*) AS active_users
FROM   daily_activity
WHERE  activity_date BETWEEN '2026-02-12' AND '2026-03-14'
  AND  exp_gained > 0
GROUP  BY activity_date;

-- (2) 보조 인덱스 추가
--     (activity_date, exp_gained) 복합으로 만들면 위 쿼리는
--     테이블 접근 없이 인덱스만으로 처리되는 커버링 인덱스가 된다.
--     (InnoDB 보조 인덱스 리프에는 PK(user_id)가 포함되므로 COUNT도 커버)
CREATE INDEX idx_da_date_exp ON daily_activity (activity_date, exp_gained);

-- (3) 동일 쿼리 재실행 — index range scan + covering index 확인
EXPLAIN ANALYZE
SELECT activity_date, COUNT(*) AS active_users
FROM   daily_activity
WHERE  activity_date BETWEEN '2026-02-12' AND '2026-03-14'
  AND  exp_gained > 0
GROUP  BY activity_date;

-- (4) 반대로 인덱스가 도움이 안 되는 경우도 확인:
--     유저 단위 집계는 PK 선두(user_id)를 그대로 타므로 보조 인덱스 불필요
EXPLAIN ANALYZE
SELECT user_id, SUM(exp_gained)
FROM   daily_activity
WHERE  user_id BETWEEN 1 AND 1000
GROUP  BY user_id;
