#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dotnet --version
dotnet fsi --nologo --warnaserror+ --exec Verify.fsx

# A negative control must fail with the expected diagnostic IN that fixture.
# A broken compiler, missing SDK or error in Lending.fsx is not a success.
report=$(mktemp)
trap 'rm -f "$report"' EXIT
reject() {
  local fixture="$1" diagnostic="$2"
  if dotnet fsi --nologo --warnaserror+ --exec "probes/$fixture.fsx" >"$report" 2>&1; then
    echo "$fixture unexpectedly compiled" >&2
    exit 1
  fi
  cat "$report"
  if ! grep -Eq "$fixture\.fsx\([0-9]+,[0-9]+\): error $diagnostic:" "$report"; then
    echo "$fixture: expected $diagnostic not found" >&2
    exit 1
  fi
  echo "$fixture: rejected ($diagnostic)"
}
reject invalid_transition FS0001
reject curry FS0001
reject missing_state FS0025
reject ignored_result FS0020
dotnet fsi --nologo --warnaserror+ --exec probes/explicit_ignore.fsx
echo "explicit_ignore: accepted"
