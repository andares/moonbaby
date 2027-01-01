#!/usr/bin/env bash
# Asserts that every workspace member's moon.mod pins the module versions that
# actually exist locally: every `"andares/moonbaby@X"` must equal the version in
# moonbaby/moon.mod and every `"andares/moonkit@X"` must equal moonkit/moon.mod.
#
# Why this needs its own gate: inside a moon.work workspace the `@version` part
# of a member import is ignored (dependencies resolve from local sources), so a
# wrong pin never breaks local checks — but `moon publish` validates the pinned
# dependency against the registry, so a stale pin fails only at release time.
#
#   tools/check_version_pins.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

read_version() {
  awk -F'"' '/^version = / { print $2; exit }' "$1"
}

moonbaby_version="$(read_version moonbaby/moon.mod)"
moonkit_version="$(read_version moonkit/moon.mod)"
if [ -z "$moonbaby_version" ] || [ -z "$moonkit_version" ]; then
  echo "check_version_pins: cannot read module versions from moonbaby/moon.mod or moonkit/moon.mod" >&2
  exit 1
fi

failed=0
checked=0
for manifest in $(git ls-files '*moon.mod'); do
  # Include moonbaby/moon.mod itself: its andares/moonkit import is the pin
  # the registry validates when moonbaby is published.
  while IFS= read -r pin; do
    module="${pin%@*}"
    version="${pin#*@}"
    want="$moonbaby_version"
    [ "$module" = "andares/moonkit" ] && want="$moonkit_version"
    checked=$((checked + 1))
    if [ "$version" != "$want" ]; then
      echo "check_version_pins: $manifest pins $module@$version but the local module is $want" >&2
      failed=1
    fi
  done < <(grep -oE '"andares/(moonbaby|moonkit)@[0-9]+\.[0-9]+\.[0-9]+"' "$manifest" | tr -d '"' || true)
done

if [ "$failed" -ne 0 ]; then
  echo "check_version_pins: FAIL (fix the pins above, or re-run 'moon work sync')" >&2
  exit 1
fi
echo "check_version_pins: OK (moonbaby $moonbaby_version, moonkit $moonkit_version; $checked pins checked)"
