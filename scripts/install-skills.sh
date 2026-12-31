#!/usr/bin/env bash
# Installs the moonbaby skill together with its companion babylite skill from
# mooncakes.io. The registry has no skill dependency mechanism, so this script
# chains the two `download` calls.
#
#   scripts/install-skills.sh [target-dir]     # default: ~/.agents/skills
#
# Overridable via environment:
#   MOONBABY_SKILL_OWNER (default: andares)
#   MOONBABY_SKILL_VERSION (default: version from moonbaby/moon.mod)
#   BABYLITE_SKILL_OWNER (default: andares)
#   BABYLITE_SKILL_VERSION (default: 0.1.0)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
target="${1:-$HOME/.agents/skills}"
moonbaby_owner="${MOONBABY_SKILL_OWNER:-andares}"
moonbaby_version="${MOONBABY_SKILL_VERSION:-$(awk -F'"' '/^version = / { print $2; exit }' "$root/moonbaby/moon.mod")}"
babylite_owner="${BABYLITE_SKILL_OWNER:-andares}"
babylite_version="${BABYLITE_SKILL_VERSION:-0.1.0}"

mkdir -p "$target"

echo "installing moonbaby skill ${moonbaby_owner}/moonbaby@${moonbaby_version} -> $target/moonbaby"
moonx moonbit-community/skills download \
  "${moonbaby_owner}/moonbaby@${moonbaby_version}" \
  --extract "$target/moonbaby"

echo "installing companion babylite skill ${babylite_owner}/babylite@${babylite_version} -> $target/babylite"
moonx moonbit-community/skills download \
  "${babylite_owner}/babylite@${babylite_version}" \
  --extract "$target/babylite"

echo "skills installed under $target (moonbaby + babylite)"
