-- =====================================================================
-- 메이플스토리 고레벨 유저 활동 분석 — MySQL 8.0 스키마
-- 원본: 넥슨 오픈API 일별 경험치 스냅샷 (Lv.285+, 2025-11-08 ~ 2026-03-14)
-- =====================================================================
USE maple_analytics;

DROP TABLE IF EXISTS daily_activity;
DROP TABLE IF EXISTS sunday_events;
DROP TABLE IF EXISTS events;
DROP TABLE IF EXISTS users;

-- 유저 차원 테이블
CREATE TABLE users (
    user_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
    name          VARCHAR(64)  NOT NULL,
    job           VARCHAR(64)  NULL,
    world         VARCHAR(32)  NULL,
    level_segment VARCHAR(16)  NULL,   -- 수집 시점 레벨 구간 (Lv.285~289 / 290~294 / 295~299 / 300)
    PRIMARY KEY (user_id),
    UNIQUE KEY uq_users_name (name)
) ENGINE = InnoDB;

-- 일별 활동 팩트 테이블 (~1,100만 행)
-- 모델링 결정: 원본의 NULL(API 조회 실패 = 관측 없음)과 0(관측됐지만
-- 경험치 획득 없음)은 의미가 다르다. 관측된 행만 적재하고,
-- "관측 없음"은 행의 부재로 표현한다 (자세한 논의는 README 참고).
CREATE TABLE daily_activity (
    user_id       INT UNSIGNED NOT NULL,
    activity_date DATE         NOT NULL,
    exp_gained    BIGINT       NOT NULL,  -- 해당 일자에 획득한 경험치 (레벨업 보정 완료값)
    PRIMARY KEY (user_id, activity_date),
    CONSTRAINT fk_da_user FOREIGN KEY (user_id) REFERENCES users (user_id)
) ENGINE = InnoDB;
-- 의도적으로 (activity_date) 보조 인덱스를 만들지 않는다.
-- queries/06_performance.sql에서 EXPLAIN ANALYZE로 추가 전후를 비교한다.

-- 비정기 이벤트 (기간형)
CREATE TABLE events (
    event_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
    event_name VARCHAR(64)  NOT NULL,
    event_type VARCHAR(32)  NULL,
    start_date DATE         NOT NULL,
    end_date   DATE         NOT NULL,
    PRIMARY KEY (event_id)
) ENGINE = InnoDB;

-- 썬데이 메이플 (매주 일요일, 유형 분류)
CREATE TABLE sunday_events (
    sunday_date DATE        NOT NULL,
    event_name  VARCHAR(64) NOT NULL,
    category    VARCHAR(16) NOT NULL,  -- 경타포스 / 사냥 / 사냥 외
    PRIMARY KEY (sunday_date)
) ENGINE = InnoDB;
