# -*- coding: utf-8 -*-
"""Wide CSV(유저 1행 × 일자 126컬럼) → MySQL 정규화 스키마 적재.

적재 전략:
  1) users: pymysql 배치 INSERT
  2) daily_activity: 임시 TSV 생성 후 LOAD DATA INFILE 시도
     (FILE 권한 / secure_file_priv 제약으로 실패하면 pymysql 배치 INSERT로 폴백)
  3) events / sunday_events: 메타 로그 파싱 후 INSERT

원본 데이터 경로와 DB 접속 정보는 모두 db_config.ini에서 읽는다
(db_config.example.ini 참고). db_config.ini는 .gitignore 처리되어 저장소에 올라가지 않는다.
"""
import configparser
import os
import sys
import tempfile
import time

import pandas as pd
import pymysql

sys.stdout.reconfigure(encoding="utf-8")
HERE = os.path.dirname(os.path.abspath(__file__))

SHOWCASE_DATE = "2025-12-13"


def _config():
    cfg = configparser.ConfigParser()
    cfg.read(os.path.join(HERE, "db_config.ini"), encoding="utf-8")
    return cfg


def get_paths() -> dict:
    """원본 데이터 경로는 db_config.ini의 [paths] data_dir에서 읽는다.
    (개인 디렉토리 구조를 코드에 하드코딩하지 않기 위함 — db_config.ini는 .gitignore 처리)
    data_dir 예: .../maple/data  (하위에 processed/, meta/ 가 있는 디렉토리)
    """
    cfg = _config()
    if not cfg.has_option("paths", "data_dir"):
        sys.exit("db_config.ini에 [paths] data_dir 를 설정하세요 (db_config.example.ini 참고)")
    d = cfg["paths"]["data_dir"]
    return {
        "src_csv":    os.path.join(d, "processed", "showcase", "daily_segment_processed.csv"),
        "event_log":  os.path.join(d, "meta", "eventlog.txt"),
        "sunday_log": os.path.join(d, "meta", "sundaylog.txt"),
    }


def get_conn():
    c = _config()["mysql"]
    return pymysql.connect(
        host=c.get("host", "127.0.0.1"), user=c["user"], password=c["password"],
        database=c["database"], charset="utf8mb4", autocommit=False,
    )


def classify_sunday(event: str) -> str:
    if "경타포스" in event:
        return "경타포스"
    if any(k in event for k in ("트레져", "룬콤보", "솔에르다", "사냥")):
        return "사냥"
    return "사냥 외"


def main():
    t0 = time.time()
    paths = get_paths()
    print("[1/4] CSV 로드 중...")
    df = pd.read_csv(paths["src_csv"])
    daily_cols = sorted([c for c in df.columns if c.startswith("Daily_")])
    print(f"  유저 {len(df):,}명 × 일자 컬럼 {len(daily_cols)}개")

    conn = get_conn()
    cur = conn.cursor()

    # ── users ────────────────────────────────────────────────
    print("[2/4] users 적재...")
    users = df[["name", "job", "world", "segment"]].copy()
    users["seq"] = range(1, len(users) + 1)
    rows = list(users[["seq", "name", "job", "world", "segment"]].itertuples(index=False, name=None))
    cur.execute("SET FOREIGN_KEY_CHECKS=0")
    cur.execute("TRUNCATE TABLE daily_activity")
    cur.execute("TRUNCATE TABLE users")
    for i in range(0, len(rows), 5000):
        cur.executemany(
            "INSERT INTO users (user_id, name, job, world, level_segment) VALUES (%s,%s,%s,%s,%s)",
            rows[i:i + 5000],
        )
    conn.commit()
    print(f"  {len(rows):,}행 완료 ({time.time() - t0:.0f}s)")

    # ── daily_activity ───────────────────────────────────────
    print("[3/4] daily_activity 적재...")
    uid = users.set_index("name")["seq"]
    # 임시 TSV는 시스템 temp에 생성한다. LOAD DATA INFILE은 secure_file_priv 디렉토리
    # 안의 파일만 허용하므로 권한이 있는 환경에서는 실패하고 아래 배치 INSERT로 폴백된다.
    tsv_path = os.path.join(tempfile.gettempdir(), "maple_daily_activity.tsv")
    n_rows = 0
    with open(tsv_path, "w", encoding="utf-8", newline="\n") as f:
        for col in daily_cols:
            # Daily_YYYY-MM-DD 컬럼 = 그 전날(activity_date)에 획득한 경험치
            act_date = (pd.to_datetime(col.replace("Daily_", "")) - pd.Timedelta(days=1)).date()
            s = df[col].dropna()
            if s.empty:
                continue
            ids = df.loc[s.index, "name"].map(uid).values
            vals = s.astype("int64").values
            for u, v in zip(ids, vals):
                f.write(f"{u}\t{act_date}\t{v}\n")
            n_rows += len(s)
    print(f"  TSV 생성: {n_rows:,}행, {os.path.getsize(tsv_path) / 1e6:.0f}MB ({time.time() - t0:.0f}s)")

    loaded = False
    try:
        cur.execute(
            "LOAD DATA INFILE %s INTO TABLE daily_activity "
            "FIELDS TERMINATED BY '\\t' LINES TERMINATED BY '\\n' "
            "(user_id, activity_date, exp_gained)",
            (tsv_path.replace("\\", "/"),),
        )
        conn.commit()
        loaded = True
        print(f"  LOAD DATA INFILE 완료 ({time.time() - t0:.0f}s)")
    except pymysql.err.OperationalError as e:
        print(f"  LOAD DATA 불가({e.args[0]}) → 배치 INSERT 폴백")

    if not loaded:
        with open(tsv_path, encoding="utf-8") as f:
            batch = []
            for line in f:
                u, d, v = line.rstrip("\n").split("\t")
                batch.append((int(u), d, int(v)))
                if len(batch) >= 10000:
                    cur.executemany(
                        "INSERT INTO daily_activity (user_id, activity_date, exp_gained) VALUES (%s,%s,%s)",
                        batch,
                    )
                    batch.clear()
            if batch:
                cur.executemany(
                    "INSERT INTO daily_activity (user_id, activity_date, exp_gained) VALUES (%s,%s,%s)",
                    batch,
                )
        conn.commit()
        print(f"  배치 INSERT 완료 ({time.time() - t0:.0f}s)")

    cur.execute("SET FOREIGN_KEY_CHECKS=1")

    # ── events / sunday_events ───────────────────────────────
    print("[4/4] events / sunday_events 적재...")
    cur.execute("TRUNCATE TABLE events")
    cur.execute("TRUNCATE TABLE sunday_events")
    ev_rows = [("겨울 쇼케이스 (기어드락 공개)", "공지", SHOWCASE_DATE, SHOWCASE_DATE)]
    with open(paths["event_log"], encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if "~" in line and ":" in line:
                rng, rest = line.split(":", 1)
                start, end = [x.strip() for x in rng.split("~")]
                parts = rest.split(":")
                ev_rows.append((parts[0].strip(), parts[1].strip() if len(parts) > 1 else None, start, end))
    cur.executemany(
        "INSERT INTO events (event_name, event_type, start_date, end_date) VALUES (%s,%s,%s,%s)", ev_rows)

    su_rows = []
    with open(paths["sunday_log"], encoding="utf-8") as f:
        for line in f:
            if ":" in line:
                d, e = line.strip().split(":", 1)
                su_rows.append((d.strip(), e.strip(), classify_sunday(e)))
    cur.executemany(
        "INSERT INTO sunday_events (sunday_date, event_name, category) VALUES (%s,%s,%s)", su_rows)
    conn.commit()
    print(f"  events {len(ev_rows)}행 / sunday_events {len(su_rows)}행")

    # 검증
    for tbl in ("users", "daily_activity", "events", "sunday_events"):
        cur.execute(f"SELECT COUNT(*) FROM {tbl}")
        print(f"  [검증] {tbl}: {cur.fetchone()[0]:,}행")
    cur.execute("SELECT MIN(activity_date), MAX(activity_date) FROM daily_activity")
    print(f"  [검증] 활동 기간: {cur.fetchone()}")
    conn.close()
    print(f"완료. 총 {time.time() - t0:.0f}초")


if __name__ == "__main__":
    main()
