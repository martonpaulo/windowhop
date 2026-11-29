#!/bin/bash
# Executable fixtures for the checksum lines of release.yml's "Update the Homebrew cask" step
# (#159): they run the step's own lines, read from the workflow, against a stub `gh`, so no
# network, token or release is involved. The cask must take a 64-digit hex digest or stop.
set -euo pipefail
cd "$(dirname "$0")/../.."
REPO_ROOT=$PWD

. "$REPO_ROOT/tests/scripts/lib/check.sh"

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT
mkdir "$SANDBOX/bin"

# The step's lines from `VERSION=` through the digest check, with the version fixed.
python3 - "$REPO_ROOT/.github/workflows/release.yml" "$SANDBOX/step.sh" <<'PY'
import sys
text = open(sys.argv[1]).read()
step = text.split("- name: Update the Homebrew cask", 1)[1]
lines = [line.strip() for line in step.split("run: |", 1)[1].splitlines()]
start = next(i for i, line in enumerate(lines) if line.startswith("VERSION="))
end = next(i for i, line in enumerate(lines) if "grep -Eqx" in line or line.startswith("if [ -z \"$SHA\""))
body = ["VERSION=1.2.3"] + lines[start + 1:end + 1] + ['printf "%s\\n" "$SHA"']
open(sys.argv[2], "w").write("\n".join(body) + "\n")
PY

# run_step GH_STDOUT GH_STATUS: the stub prints the body and exits with the status, as `gh api` does.
run_step() {
    printf '#!/bin/bash\nprintf "%%s\\n" %q\nexit %s\n' "$1" "$2" > "$SANDBOX/bin/gh"
    chmod +x "$SANDBOX/bin/gh"
    local status=0
    PATH="$SANDBOX/bin:$PATH" GITHUB_REPOSITORY=owner/app bash -e "$SANDBOX/step.sh" > "$SANDBOX/out" 2>/dev/null || status=$?
    echo "$status $(cat "$SANDBOX/out")"
}

DIGEST=0f06bcc73103196b985834af0b5b7407bde5ccfc85d30f1349b1ff207c489f68
check "a published digest becomes the cask sha256" "$(run_step "sha256:$DIGEST" 0)" "0 $DIGEST"
check "an empty digest stops the step" "$(run_step "" 0)" "1 "
check "a failed call's error body stops the step" \
    "$(run_step '{"message":"Not Found","status":"404"}' 1)" "1 "
check "a digest of another algorithm stops the step" "$(run_step "sha512:abc" 0)" "1 "

if [ "$FAILED" -gt 0 ]; then
    echo "cask-digest: $FAILED failed, $PASSED passed" >&2
    exit 1
fi
echo "cask-digest: all $PASSED checks passed"
