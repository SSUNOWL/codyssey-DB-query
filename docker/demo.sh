#!/bin/sh
set -eu

# 매번 새 DB에서 시작한다. 초기화가 실패하면 시연도 중단한다.
start_db() {
    exec sqlite3 -bail -header -box \
        -cmd '.read 01_schema.sql' -cmd '.read 02_seed.sql' \
        :memory: "$@"
}

# 원본 파일에서 "-- Q번호."로 시작해 빈 줄로 끝나는 설명과 SQL을 함께 읽는다.
query() {
    awk -v tag="$1." '
        $1 == "--" && $2 == tag { found = 1 }
        found && /^[[:space:]]*$/ { exit }
        found { print }
        END { if (!found) exit 1 }
    ' 03_queries.sql
}

case "${1:-all}" in
    all)
        start_db '.echo on' '.read 03_queries.sql' \
            '.indexes cafe_order' 'PRAGMA foreign_key_check;' 'PRAGMA integrity_check;'
        ;;
    shell)
        start_db
        ;;
    empty)
        exec sqlite3 -header -box :memory:
        ;;
    [Qq]0[1-9]|[Qq]1[0-5])
        id="Q${1#?}"
        sql=$(query "$id")
        case "$id" in
            Q13|Q14)
                start_db <<SQL
.echo on
BEGIN;
$sql
ROLLBACK;
SQL
                ;;
            Q15)
                recent=$(query Q04)
                start_db <<SQL
.print [인덱스 생성 전]
EXPLAIN QUERY PLAN
$recent
.echo on
$sql
.echo off
.print [인덱스 생성 후]
EXPLAIN QUERY PLAN
$recent
SQL
                ;;
            *)
                printf '%s\n' '.echo on' "$sql" | start_db
                ;;
        esac
        ;;
    *)
        echo '사용법: docker compose run --rm cafe [all|shell|empty|Q01~Q15]' >&2
        exit 2
        ;;
esac
