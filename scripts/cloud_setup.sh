#!/usr/bin/env bash
# Claude Code 클라우드 세션(리눅스) 준비: PostgreSQL 16 설치·실행, 서버 의존성, 마이그레이션,
# 메뉴·재료 데이터(data/seed/catalog.jsonl.gz) 넣기.
# 클라우드 환경 설정의 "설정 스크립트(setup script)" 칸에 아래 한 줄을 넣어요:
#   bash scripts/cloud_setup.sh
# 여러 번 실행해도 괜찮아요 (이미 된 단계는 건너뛰어요).
set -euo pipefail
cd "$(dirname "$0")/.."

SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi

# 1) PostgreSQL 16
if ! ls /usr/lib/postgresql/*/bin/pg_ctl >/dev/null 2>&1; then
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq postgresql >/dev/null
fi
$SUDO service postgresql start >/dev/null 2>&1 || $SUDO pg_ctlcluster --skip-systemctl-redirect "$(ls /etc/postgresql | sort -V | tail -1)" main start || true
for _ in $(seq 1 20); do
  if $SUDO -u postgres psql -qtAc "select 1" >/dev/null 2>&1; then break; fi
  sleep 1
done
$SUDO -u postgres psql -qtAc "select 1 from pg_roles where rolname='mealplan'" | grep -q 1 \
  || $SUDO -u postgres psql -qc "create role mealplan login superuser password 'mealplan'"
$SUDO -u postgres psql -qtAc "select 1 from pg_database where datname='mealplan'" | grep -q 1 \
  || $SUDO -u postgres psql -qc "create database mealplan owner mealplan"

# 2) 서버 의존성과 마이그레이션 (로컬 개발용 기본 주소를 써요)
command -v uv >/dev/null 2>&1 || pip install -q uv
cd backend
[ -f .env ] || cp .env.example .env
uv sync -q
uv run alembic upgrade head

# 3) 메뉴·재료 데이터 (이미 있으면 건너뛰어요)
uv run python -m scripts.catalog_seed load || echo "카탈로그가 이미 있어요. 다시 넣으려면: uv run python -m scripts.catalog_seed load --force"
echo "클라우드 준비 끝: DB와 메뉴·재료 데이터가 준비됐어요."
