#!/usr/bin/env bash
# Claude Code 클라우드 세션(Ubuntu) 준비: PostgreSQL 16 실행, 서버 의존성, 마이그레이션,
# 메뉴·재료 데이터(data/seed/catalog.jsonl.gz) 넣기.
# .claude/settings.json의 SessionStart 훅이 세션을 시작·재개할 때마다 불러요.
# 내 컴퓨터(CLAUDE_CODE_REMOTE가 true가 아님)에서는 아무것도 안 해요.
# 여러 번 실행해도 괜찮아요 (이미 된 단계는 건너뛰어요).
set -euo pipefail
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ] && [ "${FORCE_CLOUD_SETUP:-}" != "1" ]; then
  exit 0
fi
cd "$(dirname "$0")/.."

SUDO=""
AS_PG=(sudo -u postgres)
if [ "$(id -u)" -eq 0 ]; then
  AS_PG=(runuser -u postgres --)
else
  SUDO="sudo"
fi

# 1) PostgreSQL 16 (클라우드 이미지에 미리 깔려 있고 꺼져 있어요. 없으면 설치)
if ! ls /usr/lib/postgresql/*/bin/pg_ctl >/dev/null 2>&1; then
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq postgresql >/dev/null
fi
$SUDO service postgresql start >/dev/null 2>&1 || $SUDO pg_ctlcluster --skip-systemctl-redirect "$(ls /etc/postgresql | sort -V | tail -1)" main start || true
for _ in $(seq 1 20); do
  if "${AS_PG[@]}" psql -qtAc "select 1" >/dev/null 2>&1; then break; fi
  sleep 1
done
"${AS_PG[@]}" psql -qtAc "select 1 from pg_roles where rolname='mealplan'" | grep -q 1 \
  || "${AS_PG[@]}" psql -qc "create role mealplan login superuser password 'mealplan'"
"${AS_PG[@]}" psql -qtAc "select 1 from pg_database where datname='mealplan'" | grep -q 1 \
  || "${AS_PG[@]}" psql -qc "create database mealplan owner mealplan"

# 2) 서버 의존성과 마이그레이션 (로컬 개발용 기본 주소를 써요)
command -v uv >/dev/null 2>&1 || pip install -q uv
cd backend
[ -f .env ] || cp .env.example .env
uv sync -q
uv run alembic upgrade head

# 3) 메뉴·재료 데이터 (이미 있으면 건너뛰어요)
uv run python -m scripts.catalog_seed load || echo "카탈로그가 이미 있어요. 다시 넣으려면: uv run python -m scripts.catalog_seed load --force"
echo "클라우드 준비 끝: DB와 메뉴·재료 데이터가 준비됐어요."
