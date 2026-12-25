#!/usr/bin/env bash
set -euo pipefail
cd /marketplace
export PGUSER="${POSTGRES_USER:-shop}"
export PGDATABASE="${POSTGRES_DB:-shop}"
export PGOPTIONS="-c max_parallel_workers_per_gather=0 -c client_min_messages=warning"

TABLES=(products products_uniform)

psql_marketplace() { psql -X -v ON_ERROR_STOP=1 -P pager=off "$@"; }

active_indexes() {
    psql_marketplace -A -t -c "select coalesce(string_agg(indexname, ', ' order by indexname), 'none')
                       from pg_indexes
                       where schemaname = 'marketplace' and tablename = '$1' and indexname like 'ix_%'"
}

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
    measure)
      q="${2:?Brug: measure q1_category|q2_top20|q3_price_range <kategori> [tabel]}"
      c="${3:?Angiv kategori, fx 1 eller 101}"
      t="${4:-products}"
      printf 'Query: %s | Category: %s | Table: %s | Indexes: %s\n' "$q" "$c" "$t" "$(active_indexes "$t")"
      printf 'Warm-up (not recorded)\n'
      { echo 'explain (analyze, buffers)'; cat "queries/$q.sql"; } |
          psql_marketplace -v category_id="$c" -v tbl="marketplace.$t" > /dev/null
      for run in 1 2 3 4 5; do
          printf '\nMeasured run %s\n' "$run"
          { echo 'explain (analyze, buffers)'; cat "queries/$q.sql"; } |
              psql_marketplace -v category_id="$c" -v tbl="marketplace.$t"
      done
      ;;
    bench)
      t="${2:-products}"
      printf 'Table: %s | Indexes: %s\n\n' "$t" "$(active_indexes "$t")"
      psql_marketplace -q -v tbl="marketplace.$t" -f queries/bench.sql
      ;;
    *)
        printf '%s\n' 'Kommandoer: se README.md'
        ;;
esac