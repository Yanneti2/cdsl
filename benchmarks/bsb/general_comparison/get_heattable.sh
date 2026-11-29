#!/usr/bin/env bash

BENCH="../.."
MEM_DIR="../memory_overhead/"
OUT_DIR="graphs/table_heat"
DENSITIES=(.1 1 5 10 30 50 70 90 95 99 99.9)
STRUCTURES=(bitvectorBS jacobson rrr)
OPERATIONS=(r1 r0 s1 s0)

mkdir -p "$OUT_DIR"

if Rscript -e 'quit(status = !requireNamespace("writexl", quietly = TRUE))' 2>/dev/null; then
    TABLE_EXT="xlsx"
else
    TABLE_EXT="csv"
fi

declare -A NAME=( [bitvectorBS]=bs [jacobson]=jacobson [rrr]=rrr )

declare -A PATTERN=(
    [bitvectorBS]="${BENCH}/bitvectorBS/results/bsb-bitvectorBS-{op}-d{d}.csv"
    [jacobson]="${BENCH}/jacobsonrank/results/jacobson-bsb-{op}-d{d}.csv"
    [rrr]="${BENCH}/RRR/10kresults/bsb-rrr-new-1-10k-{op}-d{d}.csv"
)

for op in "${OPERATIONS[@]}"; do
    args=()
    for d in "${DENSITIES[@]}"; do
        for s in "${STRUCTURES[@]}"; do
            f="${PATTERN[$s]//\{op\}/$op}"
            f="${f//\{d\}/$d}"
            if [ -f "$f" ]; then
                args+=("$f" "${NAME[$s]}")
            else
                echo "aviso: $f não encontrado, ignorando" >&2
            fi
        done
    done

    [ ${#args[@]} -eq 0 ] && { echo "nenhum arquivo para $op" >&2; continue; }

    mem_args=()
    mem_csv="${MEM_DIR}memory-${op}.csv"
    if [ -f "$mem_csv" ]; then
        mem_args=(
            --memory "$mem_csv"
            --memory-output "${OUT_DIR}/htable-${op}-mem.png"
            --memory-combined "${OUT_DIR}/htable-${op}-combined.png"
        )
    fi

    Rscript table_graph.r "${args[@]}" \
    --order bs,jacobson,rrr --max-size 10000 \
    -t "Choosing Rank and Select Structures (${op})" \
    -o "${OUT_DIR}/htable-${op}.png" --table-out "${OUT_DIR}/htable-${op}.${TABLE_EXT}" \
    "${mem_args[@]}" \
    "$@"
done
