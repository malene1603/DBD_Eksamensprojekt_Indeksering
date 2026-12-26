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
    strategy)
        s="${2:?Brug: strategy S0|S1|S2|S3}"
        for t in "${TABLES[@]}"; do
            psql_marketplace -q -c "drop index if exists marketplace.ix_${t}_cat, marketplace.ix_${t}_cat_price, marketplace.ix_${t}_price_cat"
            case "$s" in
                S0) ;;
                S1) psql_marketplace -q -v tbl="marketplace.$t" -v ix="ix_${t}_cat"       -f indexes/s1_category.sql ;;
                S2) psql_marketplace -q -v tbl="marketplace.$t" -v ix="ix_${t}_cat_price" -f indexes/s2_category_price.sql ;;
                S3) psql_marketplace -q -v tbl="marketplace.$t" -v ix="ix_${t}_price_cat" -f indexes/s3_price_category.sql ;;
                *)  echo 'Brug S0, S1, S2 eller S3.' >&2; exit 2 ;;
            esac
            psql_marketplace -q -c "vacuum analyze marketplace.$t"
        done
        printf 'Strategi %s er aktiv.\n\n' "$s"
        bash "$0" sizes
        ;;
    sizes)
        psql_marketplace -c "select relname as tabel, pg_size_pretty(pg_relation_size(oid)) as stoerrelse
                     from pg_class
                     where relnamespace = 'marketplace'::regnamespace and relname in ('products', 'products_uniform')
                     order by 1;"
        psql_marketplace -c "select tablename as tabel, indexname as indeks, pg_size_pretty(pg_relation_size(format('%I.%I', schemaname, indexname)::regclass)) as stoerrelse
                     from pg_indexes
                     where schemaname = 'marketplace' and tablename in ('products', 'products_uniform')
                     order by 1, 2;"
        ;;
    inserts)
        printf 'Table: products | Indexes: %s\n\n' "$(active_indexes products)"
        psql_marketplace -q -f queries/inserts.sql
        ;;
    *)
        printf '%s\n' 'Kommandoer: se README.md'
        ;;
esac