#!/usr/bin/env bash

failures=0

check_structure() {
  local dirs=("batches" "scripts" "tests/sample_batches")
  for d in "${dirs[@]}"; do
    if [[ ! -d "$d" ]]; then
      echo "[FAIL] Phase 1 (Structure): Missing directory '$d'." >&2
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Phase 1 (Structure): Missing file 'tests/expected_output.txt'." >&2
    (( failures++ ))
  fi
}

check_scripts() {
  shopt -s nullglob
  local scripts=(scripts/*.sh)
  shopt -u nullglob

  if (( ${#scripts[@]} == 0 )); then
    echo "[FAIL] Phase 2 (Scripts): No .sh scripts found in scripts/." >&2
    (( failures++ ))
    return
  fi

  for script in "${scripts[@]}"; do
    local first_line
    IFS= read -r first_line < "$script"
    first_line="${first_line//$'\r'/}"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Phase 2 (Scripts): '$script' missing valid bash shebang." >&2
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Phase 2 (Scripts): '$script' is not executable." >&2
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] Phase 2 (Scripts): '$script' failed bash syntax check." >&2
      (( failures++ ))
    fi
  done
}

check_secrets() {
  if grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER=|CVV=|SECRET_KEY=)" batches/ scripts/ >&2; then
    echo "[FAIL] Phase 3 (Secrets): Hardcoded secret pattern detected!" >&2
    (( failures++ ))
  fi
}

check_batches() {
  shopt -s nullglob
  local files=(batches/*.csv)
  shopt -u nullglob

  if (( ${#files[@]} == 0 )); then
    echo "[FAIL] Phase 4 (Batches): No CSV files found in batches/." >&2
    (( failures++ ))
    return
  fi

  for file in "${files[@]}"; do
    if [[ ! -s "$file" ]]; then
      echo "[FAIL] Phase 4 (Batches): File '$file' is empty." >&2
      (( failures++ ))
      continue
    fi

    local line_num=0
    while IFS=, read -r tx_id category status amount extra; do
      (( line_num++ ))
      tx_id="${tx_id//$'\r'/}"
      category="${category//$'\r'/}"
      status="${status//$'\r'/}"
      amount="${amount//$'\r'/}"
      extra="${extra//$'\r'/}"

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] Phase 4 (Batches): Invalid column count in '$file' line $line_num." >&2
        (( failures++ ))
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Phase 4 (Batches): Invalid status '$status' in '$file' line $line_num." >&2
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Phase 4 (Batches): Invalid amount '$amount' in '$file' line $line_num." >&2
        (( failures++ ))
      fi
    done < "$file"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt >&2; then
    echo "[FAIL] Phase 5 (Functional Test): Output does not match tests/expected_output.txt." >&2
    (( failures++ ))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
