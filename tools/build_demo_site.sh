#!/usr/bin/env bash
# Builds the demo site into _site/ (or $1): one directory per demo under
# demo/*, each holding its built ESM bundle as main.js plus index.html.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/_site}"
case "${out%/}" in
  "" | "/" | "$root" | "$HOME")
    echo "build_demo_site: refusing unsafe output directory: $out" >&2
    exit 1
    ;;
esac

(cd "$root" && moon build --target js >/dev/null)

rm -rf "$out"
mkdir -p "$out"
if [ -d "$root/demo/assets" ]; then
  cp -R "$root/demo/assets" "$out/assets"
fi

for dir in "$root"/demo/*/; do
  # Shared support modules (demo/support) are not demo pages.
  [ -f "$dir/index.html" ] || continue
  name="$(basename "$dir")"
  mkdir -p "$out/$name"
  if [ -f "$dir/moon.mod" ]; then
    modname="$(awk -F'"' '/^name = / { print $2; exit }' "$dir/moon.mod")"
    bundle="$root/_build/js/debug/build/$modname/main/main.js"
    if [ ! -f "$bundle" ]; then
      echo "build_demo_site: missing bundle for $name: $bundle" >&2
      exit 1
    fi
    cp "$bundle" "$out/$name/main.js"
    if [ -f "$bundle.map" ]; then
      cp "$bundle.map" "$out/$name/main.js.map"
    fi
    cp "$dir/index.html" "$out/$name/index.html"
  else
    # Static page (S9 demo/08-embed): hand-written JS that loads the npm
    # package artifacts built by tools/build_npm_package.sh into dist/.
    "$root/tools/build_npm_package.sh" "$root/_build/npm/moonbaby" >/dev/null
    mkdir -p "$out/$name/dist"
    cp "$root/_build/npm/moonbaby/dist/"* "$out/$name/dist/"
    cp "$dir/index.html" "$out/$name/index.html"
    for f in "$dir"*.js; do
      if [ -f "$f" ]; then
        cp "$f" "$out/$name/"
      fi
    done
  fi
done

{
  echo '<!doctype html>'
  echo '<meta charset="utf-8">'
  echo '<title>moonbaby demos</title>'
  echo '<h1>moonbaby demos</h1>'
  echo '<ul>'
  for dir in "$out"/*/; do
    [ -d "$dir" ] || continue
    name="$(basename "$dir")"
    echo "  <li><a href=\"./$name/\">$name</a></li>"
  done
  echo '</ul>'
} > "$out/index.html"

echo "site: $out"
