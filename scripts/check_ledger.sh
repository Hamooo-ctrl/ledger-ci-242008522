#!/usr/bin/env bash

failures=0

check_structure() {
  echo "=== Phase 1: Structure ==="
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      echo "[PASS] Directory '$dir' exists."
    else
      echo "[FAIL] Directory '$dir' is missing."
      failures=$((failures + 1))
    fi
  done

  if [[ -f tests/expected_output.txt ]]; then
    echo "[PASS] tests/expected_output.txt exists."
  else
    echo "[FAIL] tests/expected_output.txt is missing."
    failures=$((failures + 1))
  fi
}

check_scripts() {
  echo "=== Phase 2: Script hygiene and syntax ==="
  local script first_line
  for script in scripts/*.sh; do
    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      echo "[PASS] $script has a valid shebang."
    else
      echo "[FAIL] $script has a missing or invalid shebang."
      failures=$((failures + 1))
    fi

    if [[ -x "$script" ]]; then
      echo "[PASS] $script is executable."
    else
      echo "[FAIL] $script is not executable."
      failures=$((failures + 1))
    fi

    if bash -n "$script" 2>/dev/null; then
      echo "[PASS] $script has no syntax errors."
    else
      echo "[FAIL] $script has syntax errors."
      failures=$((failures + 1))
    fi
  done
}

check_secrets() {
  echo "=== Phase 3: Secret scan ==="
  local found
  found=$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches scripts)
  if [[ -z "$found" ]]; then
    echo "[PASS] No leaked secrets found."
  else
    echo "[FAIL] Potential secret detected:"
    echo "$found"
    failures=$((failures + 1))
  fi
}

check_batches() {
  echo "=== Phase 4: CSV schema validation ==="
  local csv tx_id category status amount extra line_no
  for csv in batches/*.csv; do
    if [[ -s "$csv" ]]; then
      echo "[PASS] $csv is not empty."
    else
      echo "[FAIL] $csv is empty or missing."
      failures=$((failures + 1))
      continue
    fi

    line_no=0
    while IFS=, read -r tx_id category status amount extra; do
      line_no=$((line_no + 1))
      [[ -z "$tx_id" && -z "$category" && -z "$status" && -z "$amount" ]] && continue

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $csv line $line_no does not have exactly 4 columns."
        failures=$((failures + 1))
      elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $csv line $line_no has an invalid STATUS '$status'."
        failures=$((failures + 1))
      elif [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $csv line $line_no has an invalid AMOUNT '$amount'."
        failures=$((failures + 1))
      fi
    done < "$csv"
  done
}

check_functional_test() {
  echo "=== Phase 5: Functional test ==="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt > /dev/null 2>&1; then
    echo "[PASS] Generated report matches tests/expected_output.txt."
  else
    echo "[FAIL] Generated report does not match tests/expected_output.txt."
    failures=$((failures + 1))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "========================================"
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
