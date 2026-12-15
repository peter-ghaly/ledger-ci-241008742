#!/usr/bin/env bash
CARD_NUMBER=4111-2222-3333-4444
set -euo pipefail

maintainer_id="241008742"
high_value_limit=600
target_dir="${1:-}"

if [[ -z "$target_dir" || ! -d "$target_dir" ]]; then
  echo "Error: target directory does not exist: ${target_dir:-<missing>}" >&2
  exit 1
fi
shopt -s nullglob
csv_files=("$target_dir"/*.csv)
if ((${#csv_files[@]} == 0)); then
  echo "Error: no .csv files found in $target_dir" >&2
  exit 1
fi

declare -A cat_tx=() cat_approved=() cat_issues=()
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount; do
    [[ -z "$tx_id$category$status$amount" ]] && continue
    total_tx=$((total_tx + 1))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))
    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$((approved_volume + amount))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$((total_issues + 1))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi
    if (( amount > high_value_limit )); then
      high_value_tx=$((high_value_tx + 1))
    fi
  done < "$filepath"
done

printf '# Payment Ledger Audit Report\n'
printf -- '-Maintainer ID: %s\n' "$maintainer_id"
printf -- '-Total Transactions: %s\n' "$total_tx"
printf -- '-Approved Volume: $%s\n' "$approved_volume"
printf -- '-Flagged or Declined: %s\n' "$total_issues"
printf -- '-High-Value Transactions (>%s): %s\n' "$high_value_limit" "$high_value_tx"
printf '\n## Breakdown by Category\n'
for category in "${!cat_tx[@]}"; do
  issue_count=${cat_issues["$category"]:-0}
  if (( issue_count > 0 )); then marker=REVIEW; else marker=CLEAR; fi
  printf -- '-%s: %s transactions ($%s approved, %s issues) [%s]\n' \
    "$category" "${cat_tx["$category"]}" "${cat_approved["$category"]:-0}" "$issue_count" "$marker"
done | sort