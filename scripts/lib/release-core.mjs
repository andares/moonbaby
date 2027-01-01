/**
 * Pure helpers for scripts/release.mjs. No process spawning, no network, no
 * filesystem access — everything here is unit-tested by release-core.test.mjs.
 */
import { readFileSync } from 'node:fs';

/** Version bumps accepted by `pnpm release`. `major` is rejected on purpose:
 *  mooncakes refuses to publish versions >= 1.0.0 before MoonBit 1.0. */
export const BUMPS = ['patch', 'minor'];

const META_FLAGS = ['--dry-run', '--prepare-only', '--no-wait', '--manual', '--resume'];
const SKIP_NPM_PREFIX = '--skip-npm-check=';

export class ReleaseError extends Error {
  constructor(message) {
    super(message);
    this.name = 'ReleaseError';
  }
}

function abort(message) {
  throw new ReleaseError(message);
}

/**
 * Parses the CLI arguments of `pnpm release`.
 * Returns { bump: 'patch'|'minor'|null, flags: Set<string>, skipNpmCheck: string|null }.
 */
export function parseArgs(argv) {
  const args = argv.filter((a) => a !== '--');
  const flags = new Set();
  let skipNpmCheck = null;
  const positional = [];
  for (const arg of args) {
    if (arg.startsWith(SKIP_NPM_PREFIX)) {
      const reason = arg.slice(SKIP_NPM_PREFIX.length).trim();
      if (reason === '') abort('--skip-npm-check 必须带理由：--skip-npm-check=<为什么跳过 npm 包校验>');
      skipNpmCheck = reason;
      continue;
    }
    if (arg.startsWith('--')) {
      if (!META_FLAGS.includes(arg)) abort(`未知参数：${arg}（可用：${META_FLAGS.join(' ')} ${SKIP_NPM_PREFIX}<理由>）`);
      flags.add(arg);
      continue;
    }
    positional.push(arg);
  }
  if (flags.has('--manual') && flags.has('--no-wait')) {
    abort('--manual 与 --no-wait 不能同时用：--manual 不发 npm、不推 tag，没有可等待的对象');
  }
  if (flags.has('--resume')) {
    if (positional.length !== 0) abort('--resume 不接受版本位：它不 bump 版本，只把当前版本发完');
    if (flags.has('--prepare-only')) abort('--resume 不能和 --prepare-only 同时用：--resume 就是要继续把当前版本发出去');
    const version = readVersionFromRepo(new URL('../../moonbaby/moon.mod', import.meta.url));
    return { bump: null, flags, skipNpmCheck, version };
  }
  if (positional.length !== 1) {
    abort(
      `用法：pnpm release <patch|minor> [--dry-run] [--prepare-only] [--no-wait] [--manual] [--skip-npm-check=<理由>]\n` +
        `      pnpm release --resume [--no-wait] [--manual]`,
    );
  }
  if (!BUMPS.includes(positional[0])) {
    if (positional[0] === 'major') {
      abort(
        '不支持 major：MoonBit 1.0 之前 mooncakes 不接受 >= 1.0.0 的发布版本（version 1.0.0 会被 registry 拒绝）。' +
          '请用 patch 或 minor。',
      );
    }
    abort(`版本位必须是 ${BUMPS.join(' 或 ')}（收到：${positional[0]}）`);
  }
  return { bump: positional[0], flags, skipNpmCheck, version: null };
}

/** x.y.z -> bumped x.y.z. */
export function nextVersion(current, bump) {
  const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(String(current));
  if (!match) abort(`当前版本不是 x.y.z：${JSON.stringify(current)}`);
  const [major, minor, patch] = match.slice(1).map(Number);
  if (bump === 'major') abort('不支持 major：MoonBit 1.0 之前 mooncakes 不接受 >= 1.0.0 的发布版本');
  if (bump === 'minor') return `${major}.${minor + 1}.0`;
  if (bump === 'patch') return `${major}.${minor}.${patch + 1}`;
  abort(`未知版本位：${JSON.stringify(bump)}`);
}

/** Throws unless `version` is publishable under the mooncakes < 1.0.0 rule. */
export function assertPublishableVersion(version) {
  const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(String(version));
  if (!match) abort(`版本不是 x.y.z：${JSON.stringify(version)}`);
  if (Number(match[1]) >= 1) {
    abort(`版本 ${version} 不可发布：MoonBit 1.0 之前 mooncakes 不接受 >= 1.0.0 的版本`);
  }
  return version;
}

/** Reads `version = "x.y.z"` out of a moon.mod manifest (moon.mod DSL, not JSON). */
export function readMoonModVersion(text) {
  const match = /^version\s*=\s*"([^"]+)"/m.exec(text);
  if (!match) abort('moon.mod 里找不到 version = "..." 行');
  return match[1];
}

/** Replaces the `version = "..."` line of a moon.mod manifest, keeping the rest byte-identical. */
export function writeMoonModVersion(text, to) {
  const pattern = /^(version\s*=\s*")[^"]+(")/m;
  if (!pattern.test(text)) abort('moon.mod 里找不到 version = "..." 行');
  return text.replace(pattern, `$1${to}$2`);
}

/**
 * Rewrites member dependency pins `"andares/moonbaby@x.y.z"` / `"andares/moonkit@x.y.z"`.
 * Pass only the modules you want to rewrite ({ moonbaby: '0.2.0' } etc.).
 */
export function rewritePins(text, versions) {
  let next = text;
  for (const [pkg, version] of Object.entries(versions)) {
    if (!version) continue;
    const pattern = new RegExp(`("andares/${pkg}@)[0-9]+\\.[0-9]+\\.[0-9]+(")`, 'g');
    next = next.replace(pattern, `$1${version}$2`);
  }
  return next;
}

/** Drops the `version = "..."` line — used so a pure version bump is not a moonkit "change". */
export function normalizeMoonModVersion(text) {
  return text.replace(/^version\s*=\s*"[^"]*"\s*$/gm, 'version = "<ignored>"');
}

/**
 * D7: is moonkit different from the baseline tag?
 * Only a standalone version-line change in moonkit/moon.mod is ignored (so a
 * bumped-but-unpublished version does not bump again); every other tracked
 * change — including other moon.mod fields — counts.
 */
export function moonkitChanged({ baseTag, changedFiles, baseModText, headModText }) {
  if (!baseTag) return { changed: true, reason: 'no baseline tag (moonkit never published)' };
  if (!changedFiles || changedFiles.length === 0) return { changed: false, reason: `no changes since ${baseTag}` };
  const onlyMod = changedFiles.every((file) => file === 'moonkit/moon.mod');
  if (onlyMod) {
    if (typeof baseModText !== 'string' || typeof headModText !== 'string') {
      return { changed: true, reason: 'moon.mod changed (contents unavailable)' };
    }
    if (normalizeMoonModVersion(baseModText) === normalizeMoonModVersion(headModText)) {
      return { changed: false, reason: `only the version line of moon.mod differs since ${baseTag}` };
    }
  }
  return { changed: true, reason: `${changedFiles.length} file(s) changed since ${baseTag}` };
}

/**
 * Selects the moonkit tag for this release. --resume must retain a tag even
 * when moonkit is already published and therefore needs no new publish.
 */
export function moonkitTagForRelease({ target, resume, current, hasTag }) {
  if (target) return `moonkit-v${target}`;
  if (resume && hasTag(`moonkit-v${current}`)) return `moonkit-v${current}`;
  return null;
}

/**
 * Archives CHANGELOG.dev.md entries into the top of CHANGELOG.md as a new
 * `## <version> (<date>)` section. Returns:
 *   { changelog, devFileDeleted: boolean, archived: boolean, entries: number }
 * `changelog` is the original string when nothing was archived.
 */
export function archiveChangelog({ changelog, dev, version, date, moonkitLine = null }) {
  if (typeof dev !== 'string') return { changelog, devFileDeleted: false, archived: false, entries: 0 };
  const entries = dev
    .split('\n')
    .filter((line) => !line.startsWith('#') && !line.startsWith('>'))
    .join('\n')
    .trim();
  if (entries === '' && !moonkitLine) return { changelog, devFileDeleted: false, archived: false, entries: 0 };
  if (changelog === null || !changelog.includes('# Changelog\n')) {
    abort('CHANGELOG.md 缺少 "# Changelog" 标题锚点，无法归档 — 中止');
  }
  const lines = entries === '' ? [] : entries.split('\n');
  const body = [...lines];
  if (moonkitLine) {
    if (body.length > 0) body.push('');
    body.push(moonkitLine);
  }
  const section = `## ${version} (${date})\n\n${body.join('\n')}\n\n`;
  const headingEnd = changelog.indexOf('# Changelog\n') + '# Changelog\n'.length;
  const firstSection = changelog.indexOf('\n## ');
  let next;
  if (firstSection !== -1) {
    // Insert right before the first existing version section (newest first).
    const insertAt = firstSection + 1;
    next = changelog.slice(0, insertAt) + section + changelog.slice(insertAt);
  } else {
    // No version section yet: insert right after the heading, separated by a blank line.
    const rest = changelog.slice(headingEnd);
    const trimmed = rest.startsWith('\n') ? rest.slice(1) : rest;
    next = changelog.slice(0, headingEnd) + '\n' + section + trimmed;
  }
  return {
    changelog: next,
    devFileDeleted: entries !== '',
    archived: true,
    entries: lines.filter((line) => line.startsWith('- ')).length,
  };
}

/**
 * D20 guard: moonbaby may only be published once moonkit's target version is
 * the registry latest and moonbaby's pin points at it. Returns null when OK,
 * otherwise an explanation string.
 */
export function moonkitReadyForMoonbaby({ moonkitTarget, registryLatest, moonbabyPin }) {
  if (registryLatest !== moonkitTarget) {
    return `moonkit@${moonkitTarget} 尚未在 mooncakes registry 确认（最新：${registryLatest ?? '未发布'}）— 拒绝发布 moonbaby`;
  }
  if (moonbabyPin !== moonkitTarget) {
    return `moonbaby 的 moonkit pin 是 ${moonbabyPin}，与 moonkit 目标版本 ${moonkitTarget} 不一致 — 拒绝发布 moonbaby`;
  }
  return null;
}

/** Builds the gates report written to .release/gates/v<version>.json (gitignored). */
export function buildGatesReport({
  version,
  moonkitVersion = null,
  gitHash,
  ranAt,
  mode = 'preview',
  skipped = null,
  checks = [],
}) {
  return {
    version,
    moonkitVersion,
    gitHash,
    ranAt,
    mode,
    skipped,
    checks,
  };
}

/** Commands printed at the end of `--prepare-only` / after a failure. */
export function rollbackCommands({ version, moonkitTag = null }) {
  const lines = ['git reset --hard HEAD~1'];
  lines.push(`git tag -d v${version}`);
  if (moonkitTag) lines.push(`git tag -d ${moonkitTag}`);
  return lines;
}

/** Commands printed by `--manual` (the npm publish step is done by the operator). */
export function manualPublishSteps({ version, branch, moonkitTag = null, npmAlreadyPublished = false }) {
  const tags = [`refs/tags/v${version}`];
  if (moonkitTag) tags.push(`refs/tags/${moonkitTag}`);
  const steps = [];
  if (!npmAlreadyPublished) steps.push('cd _build/npm/moonbaby && npm login && npm publish --access public');
  steps.push(`git push origin ${branch} ${tags.join(' ')}`);
  steps.push(`gh release create v${version} --generate-notes`);
  return steps;
}

/** Stage-0 npm guard: reject a name owned by somebody else and a duplicate target version. */
export function npmPrecheckProblem({ packageExists, maintainers, version, versionExists, resume }, owner = 'andares') {
  if (packageExists && !maintainers.includes(owner)) {
    return `npm 包 moonbaby 已存在，但 maintainers 不含 ${owner} — 名字可能已被别人占用，中止`;
  }
  if (!resume && versionExists) {
    return `npm 上已存在 moonbaby@${version} — 中止（若是续发请用 pnpm release --resume）`;
  }
  return null;
}

/** Reads the version of a moon.mod dependency pin (`"andares/<pkg>@x.y.z"`). */
export function readPin(text, pkg) {
  const marker = `"andares/${pkg}@`;
  for (const line of text.split('\n')) {
    const at = line.indexOf(marker);
    if (at === -1) continue;
    const rest = line.slice(at + marker.length);
    const quote = rest.indexOf('"');
    const version = quote === -1 ? rest : rest.slice(0, quote);
    if (/^[0-9]+\.[0-9]+\.[0-9]+$/.test(version)) return version;
  }
  return null;
}

function readVersionFromRepo(url) {
  const text = readFileSync(url, 'utf8');
  return readMoonModVersion(text);
}
