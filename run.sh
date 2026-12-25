#!/usr/bin/env bash
set -euo pipefail
cd /marketplace
export PGUSER="${POSTGRES_USER:-shop}"
export PGDATABASE="${POSTGRES_DB:-shop}"
export PGOPTIONS="-c max_parallel_workers_per_gather=0 -c client_min_messages=warning"

TABLES=(products products_uniform)

psql_marketplace() { psql -X -v ON_ERROR_STOP=1 -P pager=off "$@"; }

command="${1:-help}"
case "$command" in
    reset)
        psql_marketplace -f database/setup.sql
        ;;
    check)
        for t in "${TABLES[@]}"; do
            n="$(psql_marketplace -A -t -c "select count(*) from marketplace.$t")"
            if [[ "$n" == 1000000 ]]; then
                printf 'PASS: %s har 1000000 rækker.\n' "$t"
            else
                printf 'FAIL: %s har %s rækker. Kør reset.\n' "$t" "$n" >&2
                exit 1
            fi
        done
        n="$(psql_marketplace -A -t -c "select count(*) from marketplace.products where category_id = 101")"
        if [[ "$n" == 100 ]]; then
            printf 'PASS: kategori 101 har præcis 100 produkter.\n'
        else
            printf 'FAIL: kategori 101 har %s produkter. Kør reset.\n' "$n" >&2
            exit 1
        fi
        ;;
    distribution)
      psql_marketplace -f queries/distribution.sql
      ;;
    *)
        printf '%s\n' 'Kommandoer: se README.md'
        ;;
esac