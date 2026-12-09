#!/bin/sh
# 인터넷 서버의 DB를 통째로 떠서 같은 폴더의 backup/ 에 둔다 (하루 한 번 cron 으로 돌린다. SETUP.md).
# - 기록 · 계정 · 사진 · 접속 기록이 모두 들어 있다 (pg_dumpall).
# - 30일보다 오래된 것은 지운다.
# - 서버가 통째로 망가지면 이 폴더도 같이 사라진다. 가끔 다른 곳(내 PC 등)으로도 내려받아 둔다.
# 되돌리기: gunzip -c backup/db-날짜.sql.gz | docker compose -f compose.yaml -f compose.server.yaml exec -T postgres psql -U postgres
set -eu
cd "$(dirname "$0")"
umask 077
mkdir -p backup
out="backup/db-$(date +%Y%m%d-%H%M).sql.gz"
docker compose -f compose.yaml -f compose.server.yaml exec -T postgres pg_dumpall -U postgres | gzip > "$out.tmp"
# 덜 떠진 파일을 백업으로 남기지 않는다.
gzip -t "$out.tmp"
[ "$(stat -c %s "$out.tmp")" -gt 2000 ]
mv "$out.tmp" "$out"
find backup -name 'db-*.sql.gz' -mtime +30 -delete
find backup -name '*.tmp' -mtime +1 -delete
echo "$(date '+%F %T') ok $out $(stat -c %s "$out") bytes"
