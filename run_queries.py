# -*- coding: utf-8 -*-
"""queries/*.sql 순차 실행 → output/*.md에 결과 표와 실행 시간 기록."""
import configparser
import glob
import os
import re
import sys
import time

import pymysql

sys.stdout.reconfigure(encoding="utf-8")
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "output")
os.makedirs(OUT, exist_ok=True)


def get_conn():
    cfg = configparser.ConfigParser()
    cfg.read(os.path.join(HERE, "db_config.ini"), encoding="utf-8")
    c = cfg["mysql"]
    return pymysql.connect(host=c.get("host", "127.0.0.1"), user=c["user"],
                           password=c["password"], database=c["database"],
                           charset="utf8mb4", autocommit=True)


def statements(path):
    sql = open(path, encoding="utf-8").read()
    sql = re.sub(r"^\s*--[^\n]*$", "", sql, flags=re.M)
    return [s.strip() for s in sql.split(";") if s.strip()]


def md_table(cols, rows, limit=200):
    out = ["| " + " | ".join(str(c) for c in cols) + " |",
           "|" + "---|" * len(cols)]
    for r in rows[:limit]:
        out.append("| " + " | ".join("" if v is None else str(v) for v in r) + " |")
    if len(rows) > limit:
        out.append(f"\n... ({len(rows):,}행 중 {limit}행 표시)")
    return "\n".join(out)


def main():
    conn = get_conn()
    cur = conn.cursor()

    # 06 재실행 대비: 기존 보조 인덱스 제거
    try:
        cur.execute("DROP INDEX idx_da_date_exp ON daily_activity")
        print("(기존 idx_da_date_exp 제거)")
    except pymysql.err.OperationalError:
        pass

    for path in sorted(glob.glob(os.path.join(HERE, "queries", "*.sql"))):
        name = os.path.basename(path)
        lines = [f"# {name} 실행 결과", ""]
        print(f"=== {name} ===")
        for i, stmt in enumerate(statements(path), 1):
            head = stmt.splitlines()[0][:80]
            t0 = time.time()
            cur.execute(stmt)
            elapsed = time.time() - t0
            if cur.description:
                cols = [d[0] for d in cur.description]
                rows = cur.fetchall()
                lines += [f"## 문장 {i} — `{head}…` ({elapsed:.2f}s, {len(rows):,}행)", "",
                          md_table(cols, rows), ""]
                print(f"  [{i}] {elapsed:6.2f}s  {len(rows):,}행  {head}")
            else:
                lines += [f"## 문장 {i} — `{head}…` ({elapsed:.2f}s, 결과 없음)", ""]
                print(f"  [{i}] {elapsed:6.2f}s  (DDL/SET)  {head}")
        out_path = os.path.join(OUT, name.replace(".sql", ".md"))
        open(out_path, "w", encoding="utf-8").write("\n".join(lines))
    conn.close()
    print("\n완료 → output/*.md")


if __name__ == "__main__":
    main()
