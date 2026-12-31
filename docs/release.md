# Release runbook (0.1.0 — not published yet)

> Status (2027-01-01, S9): **release preparation only**. Every package
> configuration, script and workflow below exists and passes local checks, but
> **nothing has been published** — no `moon publish`, no `npm publish`, no
> `moonx moonbit-community/skills publish`, not even `--dry-run`. The real
> release build/optimisation pass is led by 崔总 in the next round.

## Prepared artifacts

| Artifact | Built by | Notes |
| --- | --- | --- |
| mooncakes `andares/moonkit` | `moon package --list` / `moon publish` | library module (`moonkit/`), version from `moonkit/moon.mod` |
| mooncakes `andares/moonbaby` | `moon package --list` / `moon publish` | library module (`moonbaby/`), version from `moonbaby/moon.mod` |
| npm `moonbaby` | `tools/build_npm_package.sh` → `_build/npm/moonbaby/` | release build of `moonbaby/facade` (`dist/moonbaby.js`, ~2.6 MB, no minify, no source map), hand-written `dist/moonbaby.d.ts`, `dist/element.js` + `dist/element.d.ts`, `package.json` (`name` overridable via `MOONBABY_NPM_NAME`, version read from `moonbaby/moon.mod`), `README.md`, `LICENSE`, `NOTICE` |
| skill `moonbaby` | `moonx moonbit-community/skills publish ./skills/moonbaby --version <version>` | `skills/moonbaby/SKILL.md`; validated locally by `tools/check_skill_package.sh` |
| install script | `scripts/install-skills.sh [target]` | chains moonbaby + companion babylite `download` calls (the registry has no skill dependency mechanism) |
| CI release workflow | `.github/workflows/release.yml` | tag `v*` / `workflow_dispatch`; written, never triggered |

## Package names

- mooncakes: `andares/moonkit` then `andares/moonbaby` (namespace is the account username).
- npm: `moonbaby` (unscoped; verified unclaimed on npmjs.org on 2027-01-01 — re-check right
  before publishing). `moonkit` is already taken on npm (1.0.4), so moonkit is **not**
  published to npm; the facade bundle already contains the `moonkit/js` code.
  `MOONBABY_NPM_NAME=@andares/moonbaby tools/build_npm_package.sh` switches the name.
- skill: `moonbaby` (registry name from `skills/moonbaby/SKILL.md` frontmatter).

## Credentials

- mooncakes: `moon login` (writes `$MOON_HOME/credentials.json`; `moon whoami` shows the
  account). Both `moon publish` and the skills CLI read the same file.
- npm: an automation/classic token with publish rights for `moonbaby`
  (`npm login`, or `//registry.npmjs.org/:_authToken=...` in `~/.npmrc`).
- GitHub Actions (`release.yml`): repository secrets `MOONBIT_CREDENTIALS` (contents of
  `credentials.json`) and `NPM_TOKEN`; `GITHUB_TOKEN` is not needed for publishing.

## Release sequence (for the release round)

```bash
# 0. clean tree + every gate green
git status --short
tools/ci.sh

# 1. mooncakes: dependency first, then the library
(cd moonkit && moon publish --dry-run && moon publish)
(cd moonbaby && moon publish --dry-run && moon publish)

# 2. npm package
tools/build_npm_package.sh                      # writes _build/npm/moonbaby
(cd _build/npm/moonbaby && npm pack --dry-run)  # inspect file list first
(cd _build/npm/moonbaby && npm publish)         # unscoped -> --access public not needed

# 3. skill (version follows moonbaby/moon.mod)
moonx moonbit-community/skills publish ./skills/moonbaby --version 0.1.0

# 4. tag (the tag triggers .github/workflows/release.yml)
git tag v0.1.0 && git push origin v0.1.0
```

Notes:

- `moon publish` order matters: `andares/moonbaby` depends on `andares/moonkit@0.1.0`, so
  publish moonkit first.
- `moon publish --dry-run` validates the archive without creating a release; it is **not**
  run in the S9 preparation round.
- The release workflow re-runs `tools/ci.sh`, publishes moonkit → moonbaby, builds the
  npm package, runs `npm publish`, and publishes the skill. It has not been exercised yet.

## Verification checklist (release round)

1. External MoonBit project: `moon add andares/moonbaby` + `moon add andares/moonkit`, build a
   minimal scene against the published versions.
2. npm: `tools/check_npm_package.sh` (local `npm pack`, install the tarball in a temp
   project, `vite build` the example in `demo/08-embed/vite-example/`, headless Chrome
   checks the page reports `MOONBABY_VITE_OK`). Not run in the preparation round.
3. skill: `scripts/install-skills.sh <tmp-dir>` downloads and extracts both skills;
   frontmatter constraints pass `tools/check_skill_package.sh`.
4. Re-check `docs/release.md` numbers: npm package size (`du -sh _build/npm/moonbaby`),
   bundle size, no `import` statements in `dist/moonbaby.js`, single export `mount`.
5. Real-GPU smoke of `_site/08-embed/` and the Vite example (the automated check uses
   SwiftShader).

## Known items for the release round

- `dist/moonbaby.js` is the raw `moon build --target js --release` output (~2.6 MB,
  unminified, no source map); minify/bundle optimisation is deferred to the release round.
- The release build of the facade has been exercised by `demo/08-embed` under headless
  Chrome SwiftShader; a release-build regression sweep on a real GPU is still pending.
- `moonkit` is not published to npm (by design).
