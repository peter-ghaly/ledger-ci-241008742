#!/usr/bin/env bash
set -uo pipefail
failures=0

fail() {
  echo "[FAIL] $1" >&2
  failures=$((failures + 1))
}

check_structure() {
  local path
  for path in batches scripts tests/sample_batches; do
    if [[ ! -d "$path" ]]; then fail "Missing directory: $path"; fi
  done
  if [[ ! -f tests/expected_output.txt ]]; then fail "Missing file: tests/expected_output.txt"; fi
}

check_scripts() {
  local script first_line
  local found=0
  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue
    found=1
    IFS= read -r first_line < "$script" || true
    if [[ "$first_line" != '#!/usr/bin/env bash' && "$first_line" != '#!/bin/bash' ]]; then
      fail "$script must start with a supported Bash shebang"
    fi
    if [[ ! -x "$script" ]]; then fail "$script is not executable"; fi
    if ! bash -n "$script"; then fail "$script has syntax errors"; fi
  done
  if (( found == 0 )); then fail 'No shell scripts found in scripts/'; fi
}

check_secrets() {
  local matches
  if matches=$(grep -rnE --exclude='check_ledger.sh' 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/); then
    fail "Possible secret found:\n$matches"
  else
    local status=$?
    if (( status > 1 )); then fail 'Secret scan could not read its input'; fi
  fi
}

check_batches() {
  local file line tx_id category status amount extra line_no
  local found=0
  shopt -s nullglob
  local files=(batches/*.csv)
  if ((${#files[@]} == 0)); then fail 'No CSV batches found'; return; fi
  for file in "${files[@]}"; do
    found=1
    if [[ ! -s "$file" ]]; then fail "$file is empty"; continue; fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}${category:-}${status:-}${amount:-}${extra:-}" ]]; do
      line_no=$((line_no + 1))
      if [[ -z "${tx_id:-}" || -z "${category:-}" || -n "${extra:-}" ]]; then
        fail "$file line $line_no must have exactly 4 columns and non-empty ID/category"; continue
      fi
      if [[ ! "${status:-}" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then fail "$file line $line_no has invalid status"; fi
      if [[ ! "${amount:-}" =~ ^[0-9]+$ ]] || (( 10#${amount:-0} <= 0 )); then fail "$file line $line_no amount must be a positive integer"; fi
    done < "$file"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    fail 'Functional report comparison failed'
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo 'RESULT: ALL CHECKS PASSED!'
  exit 0
fi
echo "RESULT: $failures CHECK(S) FAILED!" >&2
exit 1