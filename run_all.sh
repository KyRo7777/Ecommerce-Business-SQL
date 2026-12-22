#!/usr/bin/env bash
# Rebuilds everything from the raw files in data/. Needs PostgreSQL 16 (database "olist") and python3 with pandas, scipy, matplotlib.
# Run from the repo root:  bash run_all.sh
set -euo pipefail
export PAGER=cat
mkdir -p results images
psql -d olist -q -v ON_ERROR_STOP=1 -f sql/01_schema.sql
psql -d olist -q -v ON_ERROR_STOP=1 -f sql/02_load_clean.sql
psql -d olist -q -v ON_ERROR_STOP=1 -f sql/05_views_functions.sql      # views come before tests and analysis, they read them
psql -d olist -q -v ON_ERROR_STOP=1 -f sql/03_tests.sql
psql -d olist -q -v ON_ERROR_STOP=1 -f sql/04_analysis.sql
python3 checks/pandas_check.py
python3 charts/make_charts.py
