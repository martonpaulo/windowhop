# shellcheck shell=bash
# The one counter the script fixtures share: source it, call `check LABEL ACTUAL EXPECTED` per
# assertion, and read PASSED and FAILED at the end. A failing check is counted and reported
# instead of ending the run.
PASSED=0
FAILED=0
check() { # $1 label, $2 actual, $3 expected
    if [ "$2" = "$3" ]; then
        PASSED=$((PASSED + 1))
    else
        FAILED=$((FAILED + 1))
        echo "FAIL: $1" >&2
        echo "  expected: $3" >&2
        echo "  actual:   $2" >&2
    fi
}
