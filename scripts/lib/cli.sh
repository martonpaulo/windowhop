# shellcheck shell=bash
# The command-line helpers every release script sources (#1678), so a fix lands once. A script
# defines usage() and sources this file right after `set -euo pipefail`:
#   . "$(dirname "${BASH_SOURCE[0]}")/lib/cli.sh"

# PlistBuddy, replaceable for tests, and the app's Info.plist, relative to the repository root.
PLIST_BUDDY=${PLIST_BUDDY:-/usr/libexec/PlistBuddy}
PLIST=Support/Info.plist

# A usage error: the message, then the usage, exit 2.
fail_usage() { echo "error: $1" >&2; usage >&2; exit 2; }
# An option that needs a value: $1 the option, $2 what follows it.
need_value() { [[ $# -ge 2 && -n $2 && $2 != --* ]] || fail_usage "$1 needs a value"; }
# A failure: the message, exit 1.
die() { echo "error: $1" >&2; exit 1; }
# The one registered signing identity, by the name of its certificate (#2973); no other ever signs, and a
# script takes it from here only. Its team is the part in parentheses.
DEVELOPER_ID='Developer ID Application: Marton Paulo (TBN79KU9ML)'
DEVELOPER_TEAM=${DEVELOPER_ID##*\(}
DEVELOPER_TEAM=${DEVELOPER_TEAM%\)}
# The signing identity of every build (#2970): prints the SHA-1 of a valid DEVELOPER_ID certificate of
# the keychain, as two leaves can share a name. $1 the wanted one, a name or a SHA-1;
# empty finds the only one. Only in CI (CI=true), a test build with none, or with $1 `-`, prints `-` (ad hoc).
signing_identity() {
  local wanted=$1 found count upper
  if [[ $wanted == - ]]; then
    [[ ${CI:-} == true ]] || die 'only a test build in CI may be ad hoc; sign with a Developer ID Application certificate'
    echo -; return
  fi
  # «<SHA-1> <name>» of each certificate `security` lists as valid.
  found=$({ security find-identity -v -p codesigning 2>/dev/null || true; } \
    | sed -nE 's/^ *[0-9]+\) ([0-9A-F]{40}) "(Developer ID Application: .*)"$/\1 \2/p' \
    | NAME=$DEVELOPER_ID awk 'substr($0, 42) == ENVIRON["NAME"]')
  if [[ -n $wanted ]]; then
    upper=$(printf '%s' "$wanted" | tr '[:lower:]' '[:upper:]')
    found=$(WANTED=$wanted UPPER=$upper awk '$1 == ENVIRON["UPPER"] || substr($0, 42) == ENVIRON["WANTED"]' <<<"$found")
    [[ -n $found ]] || die "\"$wanted\" is not a valid Developer ID Application certificate of team $DEVELOPER_TEAM in the keychain"
  elif [[ -z $found ]]; then
    [[ ${CI:-} == true ]] || die "no valid Developer ID Application certificate of team $DEVELOPER_TEAM in the keychain; every build is signed with it"
    echo -; return
  fi
  count=$(wc -l <<<"$found" | tr -d ' ')
  (( count == 1 )) || die "$count valid Developer ID Application certificates match; set DEVELOPER_ID_IDENTITY to the SHA-1 of one"
  echo "${found%% *}"
}
# Stops unless the app $1 has a valid signature by a Developer ID Application certificate, which Apple
# marks with this extension (TN3127), of the registered team (#2973); an install target and a release
# artifact take no other (#2970).
require_developer_id() {
  [[ -d $1 ]] || die "$1 not found"
  local requirement='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
  codesign --verify --deep --strict -R "=$requirement and certificate leaf[subject.OU] = \"$DEVELOPER_TEAM\"" "$1" >&2 \
    || die "$1 is not signed with a Developer ID Application certificate of team $DEVELOPER_TEAM"
}
