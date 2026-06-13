# -*- coding: utf-8 -*-
import configparser
import os
import re
import sys

import pymysql

sys.stdout.reconfigure(encoding="utf-8")
HERE = os.path.dirname(os.path.abspath(__file__))

cfg = configparser.ConfigParser()
cfg.read(os.path.join(HERE, "db_config.ini"), encoding="utf-8")
c = cfg["mysql"]
conn = pymysql.connect(host=c.get("host"), user=c["user"], password=c["password"],
                       database=c["database"], charset="utf8mb4", autocommit=True)
cur = conn.cursor()

sql = open(os.path.join(HERE, "schema.sql"), encoding="utf-8").read()
sql = re.sub(r"--[^\n]*", "", sql)  # 주석 제거
for stmt in [s.strip() for s in sql.split(";") if s.strip()]:
    cur.execute(stmt)

cur.execute("SHOW TABLES")
print("tables:", [r[0] for r in cur.fetchall()])
conn.close()
