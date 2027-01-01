#!/usr/bin/env node
/**
 * One-command release for moonbaby (spec:
 * specs/是这样啊-现在明面上10个阶段都完成了-但是最后一个阶段其实还要再调整一下-你检.md).
 *
 *   pnpm release <patch|minor> [--dry-run] [--prepare-only] [--no-wait] [--manual]
 *   pnpm release --resume [--no-wait] [--manual]
 *
 * Flow (stages 0-7):
 *   0. preconditions (zero writes): clean tree, on default branch, not behind origin,
 *      moon login / gh auth, version pins, local versions == registry latest,
 *      target tags free, npm state.
 *   1. plan: does moonkit change since the baseline tag `moonkit-v<latest published>`?
 *      next versions (moonbaby always, moonkit only when changed, same bump).
 *      `--dry-run` stops here.
 *   2. writes (reversible): moon.mod versions, workspace moon.mod pins,
 *      CHANGELOG.dev.md -> CHANGELOG.md archive.
 *   3. gates (on the written tree): tools/ci.sh, `moon package --list`,
 *      `moon publish --dry-run` (moonkit, when logged in), tools/check_npm_package.sh.
 *      Any failure restores the written files and aborts.
 *   4. local commit + annotated tags (`v<x.y.z>`, plus `moonkit-v<x.y.z>` when
 *      moonkit is released). `--prepare-only` stops here and prints the rollback.
 *   5. final confirmation: re-assert a clean tree, print the gates report path,
 *      require typing the target moonbaby version.
 *   6. publish (irreversible): moonkit first (when changed) -> verify the registry
 *      -> assert the moonbaby pin -> moonbaby. `--manual` stops after mooncakes
 *      (no branch/tag push, no workflow run) and prints the npm steps.
 *      Otherwise push the branch + tags (the tag triggers publish.yml -> npm stage publish).
 *   7. wait: ci.yml conclusion success -> publish.yml staged -> approval hint ->
 *      poll npm until the version is public -> `gh release create`.
 *
 * The script never commits anything outside the release files it wrote and never
 * pushes when `--manual` is used. `--dry-run` / `--prepare-only` never publish.
 */
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline/promises';

import {
  archiveChangelog,
  assertPublishableVersion,
  buildGatesReport,
  manualPublishSteps,
  moonkitChanged,
  moonkitReadyForMoonbaby,
  moonkitTagForRelease,
  nextVersion,
  npmPrecheckProblem,
  parseArgs,
  readMoonModVersion,
  readPin,
  ReleaseError,
  rewritePins,
  rollbackCommands,
  writeMoonModVersion,
} from './lib/release-core.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const MOONBABY_MODULE = 'andares/moonbaby';
const MOONKIT_MODULE = 'andares/moonkit';
const NPM_NAME = 'moonbaby';
const MOONBABY_MOD = join(ROOT, 'moonbaby/moon.mod');
const MOONKIT_MOD = join(ROOT, 'moonkit/moon.mod');
const CHANGELOG = join(ROOT, 'CHANGELOG.md');
const CHANGELOG_DEV = join(ROOT, 'CHANGELOG.dev.md');
const GATES_DIR = join(ROOT, '.release/gates');

const C = {
  reset: '\x1b[0m',
  dim: '\x1b[2m',
  bold: '\x1b[1m',
  red: '\x1b[31m',
  green: '\x1b[32m',
  yellow: '\x1b[33m',
};

const step = (text) => console.log(`\n${C.dim}▸${C.reset} ${C.bold}${text}${C.reset}`);
const note = (text) => console.log(`  ${C.dim}${text}${C.reset}`);
const ok = (text) => console.log(`  ${C.green}✓${C.reset} ${text}`);
const warn = (text) => console.log(`  ${C.yellow}!${C.reset} ${text}`);
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

function run(cmd, args, { cwd = ROOT, capture = false, allowFail = false } = {}) {
  const res = spawnSync(cmd, args, {
    cwd,
    stdio: capture ? 'pipe' : 'inherit',
    encoding: 'utf8',
    timeout: 60 * 60_000,
  });
  if (res.error) throw new ReleaseError(`${cmd} 执行失败：${res.error.message}`);
  if (res.status !== 0 && !allowFail) {
    const tail = capture ? (res.stderr || res.stdout || '').trim() : '';
    throw new ReleaseError(`${cmd} ${args.join(' ')} 退出码 ${res.status}${tail ? `\n${tail}` : ''}`);
  }
  return { status: res.status, stdout: (res.stdout || '').trim(), stderr: (res.stderr || '').trim() };
}

function gitOut(args) {
  return run('git', args, { capture: true }).stdout;
}

function currentBranch() {
  const branch = gitOut(['branch', '--show-current']);
  if (!branch) throw new ReleaseError('无法确定当前分支（detached HEAD？）— 中止');
  return branch;
}

function defaultBranch() {
  const res = run('git', ['symbolic-ref', '--short', 'refs/remotes/origin/HEAD'], { capture: true, allowFail: true });
  if (res.status === 0 && res.stdout.startsWith('origin/')) return res.stdout.replace(/^origin\//, '');
  return 'master';
}

function assertClean(what) {
  const dirty = gitOut(['status', '--porcelain']);
  if (dirty !== '') {
    throw new ReleaseError(
      `工作区不干净（${what}）：${dirty.split('\n').join('\n  ')}\n` +
        `pnpm release 只 push、绝不 commit；先提交或 stash 本轮之外的全部改动再发版。`,
    );
  }
}

function tagExists(tag) {
  return run('git', ['rev-parse', '-q', '--verify', `refs/tags/${tag}`], { capture: true, allowFail: true }).status === 0;
}

function remoteTagExists(tag) {
  return run('git', ['ls-remote', '--exit-code', '--tags', 'origin', `refs/tags/${tag}`], { capture: true, allowFail: true }).status === 0;
}

async function mooncakesLatest(module) {
  const res = await fetch(`https://mooncakes.io/api/v0/registry/modules/${module}`, {
    headers: { accept: 'application/json' },
  }).catch((error) => {
    throw new ReleaseError(`mooncakes registry 查询失败（${module}）：${error.message}`);
  });
  if (res.status === 404) return { published: false, latest: null };
  if (!res.ok) throw new ReleaseError(`mooncakes registry 查询失败：${module} HTTP ${res.status}`);
  const data = await res.json();
  return { published: true, latest: typeof data.version === 'string' ? data.version : null };
}

async function waitForMooncakesVersion(module, target, { attempts = 15, delayMs = 2000 } = {}) {
  let state = await mooncakesLatest(module);
  for (let i = 0; i < attempts && state.latest !== target; i++) {
    await sleep(delayMs);
    state = await mooncakesLatest(module);
  }
  return state.latest;
}

async function npmPackageInfo() {
  const res = await fetch(`https://registry.npmjs.org/${NPM_NAME}`, {
    headers: { accept: 'application/json' },
  }).catch((error) => {
    throw new ReleaseError(`npm registry 查询失败：${error.message}`);
  });
  if (res.status === 404) return { exists: false, maintainers: [] };
  if (!res.ok) throw new ReleaseError(`npm registry 查询失败：${NPM_NAME} HTTP ${res.status}`);
  const data = await res.json();
  const maintainers = [];
  if (Array.isArray(data.maintainers)) {
    for (const entry of data.maintainers) {
      if (entry && typeof entry.name === 'string' && entry.name !== '') maintainers.push(entry.name);
    }
  }
  return { exists: true, maintainers };
}

async function npmExists(path) {
  const res = await fetch(`https://registry.npmjs.org/${NPM_NAME}${path}`, {
    headers: { accept: 'application/json' },
  }).catch((error) => {
    throw new ReleaseError(`npm registry 查询失败：${error.message}`);
  });
  if (res.status === 404) return false;
  if (!res.ok) throw new ReleaseError(`npm registry 查询失败：${NPM_NAME}${path} HTTP ${res.status}`);
  return true;
}

function moonLoggedIn() {
  const res = run('moon', ['whoami'], { capture: true, allowFail: true });
  if (res.status !== 0) return { ok: false, who: null };
  const who = res.stdout.split('\n')[0].trim();
  if (who === '' || /Not logged in/i.test(res.stdout)) return { ok: false, who: null };
  return { ok: true, who };
}

function ghLoggedIn() {
  const res = run('gh', ['auth', 'status'], { capture: true, allowFail: true });
  return res.status === 0;
}

async function ask(question) {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  try {
    return await rl.question(question);
  } finally {
    rl.close();
  }
}

function mainChecks() {
  const checks = [];
  const record = (name, status, detail) => {
    checks.push({ name, status, detail });
    let mark = `${C.dim}·${C.reset}`;
    if (status === 'fail') mark = `${C.red}✗${C.reset}`;
    if (status === 'pass') mark = `${C.green}✓${C.reset}`;
    console.log(`  ${mark} ${name} — ${detail}`);
    return status;
  };
  return { checks, record };
}

function writeGatesReport(report) {
  mkdirSync(GATES_DIR, { recursive: true });
  const path = join(GATES_DIR, `v${report.version}.json`);
  writeFileSync(path, JSON.stringify(report, null, 2) + '\n', 'utf8');
  return path;
}

function writeFileIfChanged(path, next) {
  const before = readFileSync(path, 'utf8');
  if (before === next) return false;
  writeFileSync(path, next, 'utf8');
  return true;
}

function manifestPaths() {
  // moonbaby/moon.mod must be included: its andares/moonkit pin has to move
  // together with the moonkit version in the same release commit.
  return gitOut(['ls-files', '*moon.mod'])
    .split('\n')
    .filter((path) => path !== '');
}

/** Resolves the moonkit baseline (registry latest -> tag) and whether moonkit changes. */
function detectMoonkitChange({ resume, registryKit }) {
  const kitMod = readFileSync(MOONKIT_MOD, 'utf8');
  if (resume) {
    const changed = registryKit.latest !== readMoonModVersion(kitMod);
    return {
      changed,
      reason: changed ? 'resume：moonkit 目标版本尚未在 registry 上' : 'resume：moonkit 已在 registry 上',
      baselineTag: null,
    };
  }
  if (!registryKit.published) {
    return { changed: true, reason: 'moonkit 尚未发布过（无基线 tag）', baselineTag: null };
  }
  const baselineTag = `moonkit-v${registryKit.latest}`;
  if (!tagExists(baselineTag)) {
    return { changed: true, reason: `基线 tag ${baselineTag} 不存在（按有变更处理）`, baselineTag };
  }
  const changedFiles = gitOut(['diff', '--name-only', `${baselineTag}..HEAD`, '--', 'moonkit/'])
    .split('\n')
    .filter((line) => line !== '');
  const baseModText = run('git', ['show', `${baselineTag}:moonkit/moon.mod`], { capture: true, allowFail: true }).stdout;
  const result = moonkitChanged({ baseTag: baselineTag, changedFiles, baseModText, headModText: kitMod });
  return { ...result, baselineTag, changedFiles };
}

async function runGates(plan, { record, skipNpmCheck, loggedIn }) {
  step('门禁（在已写入版本的树上跑，即将要发布的那份内容）');
  const script = (label, cmd, args, opts = {}) => {
    console.log(`  ${C.dim}$ ${cmd} ${args.join(' ')}${C.reset}`);
    run(cmd, args, opts);
    record(label, 'pass', `${cmd} ${args.join(' ')}`);
  };
  script('tools/ci.sh', 'bash', ['tools/ci.sh']);
  script('moon-package-moonbaby', 'moon', ['package', '--list'], { cwd: join(ROOT, 'moonbaby'), capture: true });
  script('moon-package-moonkit', 'moon', ['package', '--list'], { cwd: join(ROOT, 'moonkit'), capture: true });
  if (loggedIn.ok && plan.moonkit) {
    script('moon-publish-dry-run-moonkit', 'moon', ['publish', '--dry-run'], { cwd: join(ROOT, 'moonkit') });
    record(
      'moon-publish-dry-run-moonbaby',
      'informational',
      '推到 moonkit 发布之后、moonbaby 发布之前再跑（避免依赖校验误伤）',
    );
  } else if (loggedIn.ok) {
    record('moon-publish-dry-run-moonkit', 'informational', 'moonkit 本轮不发布（无变更或已在 registry 上）— 跳过 dry-run');
  } else {
    record('moon-publish-dry-run', 'informational', 'moon 未登录 — 跳过 dry-run（发布前会要求登录）');
  }
  if (skipNpmCheck) {
    record('check-npm-package', 'informational', `已跳过（--skip-npm-check=${skipNpmCheck}）`);
  } else {
    script('check-npm-package', 'bash', ['tools/check_npm_package.sh']);
  }
  return plan;
}

function rollbackWrittenFiles(paths) {
  if (paths.length === 0) return;
  run('git', ['checkout', '--', ...paths], { capture: true });
}

function describePlan(plan, checks) {
  console.log(`\n${C.bold}发版计划${C.reset}`);
  console.log(`  moonbaby   ${plan.previousVersion} → ${C.green}${plan.version}${C.reset}  (mooncakes andares/moonbaby + npm ${NPM_NAME})`);
  if (plan.moonkit) {
    console.log(`  moonkit    ${plan.moonkit.previous} → ${C.green}${plan.moonkit.target}${C.reset}  (mooncakes andares/moonkit)`);
  } else {
    console.log(`  moonkit    不变（${plan.kitReason}）`);
  }
  console.log(`  分支       ${plan.branch}（本地领先远端 ${plan.ahead} 个 commit，将在外发时一并 push）`);
  console.log(`  tag        v${plan.version}${plan.moonkitTag ? ` + ${plan.moonkitTag}` : ''}`);
  if (plan.manual) console.log('  npm        --manual：不推 tag、不触发 workflow，由崔总本机 2FA 直发');
  else console.log('  npm        推 tag 触发 publish.yml → `npm stage publish`（staged，需 2FA 批准）');
  console.log('  GitHub     gh release create v' + plan.version + ' --generate-notes（公开后）');
  console.log(`  检查       ${checks.filter((c) => c.status === 'pass').length} pass / ${checks.filter((c) => c.status === 'informational').length} informational`);
}

async function main() {
  const parsed = parseArgs(process.argv.slice(2));
  const { flags, skipNpmCheck } = parsed;
  const dryRun = flags.has('--dry-run');
  const prepareOnly = flags.has('--prepare-only');
  const noWait = flags.has('--no-wait');
  const manual = flags.has('--manual');
  const resume = flags.has('--resume');
  const preparing = dryRun || prepareOnly;

  const babyModBefore = readFileSync(MOONBABY_MOD, 'utf8');
  const kitModBefore = readFileSync(MOONKIT_MOD, 'utf8');
  const curBaby = readMoonModVersion(babyModBefore);
  const curKit = readMoonModVersion(kitModBefore);

  step('阶段 0 · 前置检查（零写入）');
  const { checks, record } = mainChecks();

  if (!assertCleanSafe('前置检查')) {
    process.exitCode = 1;
    return;
  }

  const branch = currentBranch();
  const base = defaultBranch();
  if (branch !== base) {
    record('branch', 'fail', `当前分支 ${branch} 不是默认分支 ${base}`);
    throw new ReleaseError(`当前分支 ${branch} 不是默认分支 ${base} — 中止（发版必须在默认分支上）`);
  }
  record('branch', 'pass', branch);

  run('git', ['fetch', 'origin'], { capture: true });
  const ahead = Number(gitOut(['rev-list', '--count', `origin/${branch}..HEAD`]));
  const behind = Number(gitOut(['rev-list', '--count', `HEAD..origin/${branch}`]));
  if (behind > 0) {
    record('sync', 'fail', `本地落后 origin/${branch} ${behind} 个 commit`);
    throw new ReleaseError(`本地落后 origin/${branch} ${behind} 个 commit — 中止：先 git pull --rebase origin ${branch} 再发版`);
  }
  record('sync', 'pass', `本地领先远端 ${ahead} 个 commit（外发时会一并 push，不会提交任何东西）`);

  const loggedIn = moonLoggedIn();
  const ghOk = ghLoggedIn();
  if (preparing) {
    record('moon-login', loggedIn.ok ? 'pass' : 'informational', loggedIn.ok ? `moon whoami = ${loggedIn.who}` : '未登录（dry-run/prepare-only 允许；真正外发前需要 moon login）');
    record('gh-auth', ghOk ? 'pass' : 'informational', ghOk ? 'gh 已登录' : '未登录（dry-run/prepare-only 允许；阶段 7 需要 gh）');
  } else {
    if (!loggedIn.ok) {
      record('moon-login', 'fail', 'moon whoami 未登录');
      throw new ReleaseError('moon 未登录 — 先 `moon login`（或对首版用 --manual 本机 npm 直发）');
    }
    record('moon-login', 'pass', `moon whoami = ${loggedIn.who}`);
    if (!ghOk) {
      record('gh-auth', 'fail', 'gh auth status 未登录');
      throw new ReleaseError('gh 未登录 — 先 `gh auth login`（阶段 7 要建 GitHub Release / 查 workflow）');
    }
    record('gh-auth', 'pass', 'gh 已登录');
  }

  const pinRes = run('bash', ['tools/check_version_pins.sh'], { capture: true, allowFail: true });
  if (pinRes.status !== 0) {
    record('version-pins', 'fail', pinRes.stderr.trim() || pinRes.stdout.trim());
    throw new ReleaseError(`版本 pin 不一致 — 中止：\n${pinRes.stderr.trim()}`);
  }
  record('version-pins', 'pass', pinRes.stdout.trim());

  const registryKit = await mooncakesLatest(MOONKIT_MODULE);
  const registryBaby = await mooncakesLatest(MOONBABY_MODULE);
  record(
    'registry-state',
    'informational',
    `andares/moonkit 最新 ${registryKit.latest ?? '未发布'} · andares/moonbaby 最新 ${registryBaby.latest ?? '未发布'}`,
  );

  if (!resume) {
    if ((registryBaby.latest ?? '0.1.0') !== curBaby) {
      record('local-version', 'fail', `本地 moonbaby ${curBaby} != registry 最新 ${registryBaby.latest}`);
      throw new ReleaseError(
        `本地 moonbaby/moon.mod 版本 ${curBaby} 与 registry 最新 ${registryBaby.latest ?? '未发布'} 不一致 — 中止（避免基于漂移的版本号发版）`,
      );
    }
    if ((registryKit.latest ?? '0.1.0') !== curKit) {
      record('local-version', 'fail', `本地 moonkit ${curKit} != registry 最新 ${registryKit.latest}`);
      throw new ReleaseError(
        `本地 moonkit/moon.mod 版本 ${curKit} 与 registry 最新 ${registryKit.latest ?? '未发布'} 不一致 — 中止`,
      );
    }
    record('local-version', 'pass', `本地版本与 registry 一致（moonbaby ${curBaby} / moonkit ${curKit}）`);
  }

  const kit = detectMoonkitChange({ resume, registryKit });
  const version = resume ? curBaby : nextVersion(curBaby, parsed.bump);
  assertPublishableVersion(version);
  let moonkitTarget = null;
  if (kit.changed) {
    moonkitTarget = resume ? curKit : nextVersion(curKit, parsed.bump);
  }
  if (moonkitTarget) assertPublishableVersion(moonkitTarget);
  // The tag belongs to the release, not to the publish decision: on --resume
  // moonkit may already be on the registry while its tag still needs pushing.
  const moonkitTag = moonkitTagForRelease({ target: moonkitTarget, resume, current: curKit, hasTag: tagExists });

  if (!resume) {
    for (const tag of [`v${version}`, ...(moonkitTarget ? [`moonkit-v${moonkitTarget}`] : [])]) {
      if (tagExists(tag) || remoteTagExists(tag)) {
        record('tags-free', 'fail', `tag ${tag} 已存在`);
        throw new ReleaseError(`tag ${tag} 已存在 — 中止（换个版本或先确认是否已发过）`);
      }
    }
    record('tags-free', 'pass', `v${version}${moonkitTarget ? ` / moonkit-v${moonkitTarget}` : ''} 均未占用`);
  } else {
    const head = gitOut(['rev-parse', 'HEAD']);
    const resumeTags = [`v${version}`, ...(moonkitTag ? [moonkitTag] : [])];
    for (const tag of resumeTags) {
      if (tagExists(tag) && gitOut(['rev-list', '-n', '1', tag]) !== head) {
        record('tags-resume', 'fail', `tag ${tag} 不指向 HEAD`);
        throw new ReleaseError(`tag ${tag} 存在但不指向 HEAD — 中止（--resume 只续发当前 HEAD 这一版）`);
      }
    }
    const tag = `v${version}`;
    if (!tagExists(tag)) {
      record('tags-resume', 'fail', `${tag} 不存在`);
      throw new ReleaseError(
        `--resume 需要本地已有 release tag ${tag}（它只续发已提交的版本）— 正常发版请用 pnpm release <patch|minor>`,
      );
    }
    record('tags-resume', 'pass', `${resumeTags.join('、')} 均指向当前 HEAD`);
  }

  const npmPackage = await npmPackageInfo();
  const npmHasPackage = npmPackage.exists;
  const npmHasVersion = await npmExists(`/${version}`);
  record(
    'npm-state',
    'informational',
    `moonbaby ${npmHasPackage ? '已存在' : '未被占'} · ${version} ${npmHasVersion ? '已存在' : '未存在'}`,
  );
  const npmProblem = npmPrecheckProblem({
    packageExists: npmHasPackage,
    maintainers: npmPackage.maintainers,
    version,
    versionExists: npmHasVersion,
    resume,
  });
  if (npmProblem) {
    record('npm-access', 'fail', npmProblem);
    throw new ReleaseError(npmProblem);
  }
  record('npm-access', 'pass', '包名归属与目标版本检查通过');

  if (!manual && !preparing) {
    warning('npm 侧依赖 npmjs.com 上已配置的 trusted publisher（本地无法无交互校验）；未配置或首次发版请改用 --manual。');
  }

  const plan = {
    version,
    previousVersion: curBaby,
    moonkit: moonkitTarget ? { target: moonkitTarget, previous: curKit } : null,
    kitReason: kit.reason,
    baselineTag: kit.baselineTag ?? null,
    branch,
    ahead,
    manual,
    noWait,
    resume,
    moonkitTag,
  };
  record('moonkit-changed', kit.changed ? 'pass' : 'informational', kit.reason);

  step('阶段 1 · 计算与计划');
  describePlan(plan, checks);

  if (dryRun) {
    const report = buildGatesReport({
      version,
      moonkitVersion: moonkitTarget,
      gitHash: gitOut(['rev-parse', '--short=12', 'HEAD']),
      ranAt: new Date().toISOString(),
      mode: 'preview',
      skipped: skipNpmCheck ? { name: '--skip-npm-check', reason: skipNpmCheck } : null,
      checks,
    });
    const path = writeGatesReport(report);
    console.log(`\n${C.yellow}--dry-run：只打印计划，没有改动任何文件${C.reset}`);
    note(`gates 报告：${path}`);
    return;
  }

  // Stage 2 · writes (reversible)
  const touched = [];
  if (!resume) {
    step('阶段 2 · 写入版本 / pin / CHANGELOG（可回退）');
    if (writeFileIfChanged(MOONBABY_MOD, writeMoonModVersion(babyModBefore, version))) touched.push('moonbaby/moon.mod');
    if (moonkitTarget && writeFileIfChanged(MOONKIT_MOD, writeMoonModVersion(kitModBefore, moonkitTarget))) {
      touched.push('moonkit/moon.mod');
    }
    const pins = { moonbaby: version, moonkit: moonkitTarget ?? undefined };
    for (const path of manifestPaths()) {
      const full = join(ROOT, path);
      const before = readFileSync(full, 'utf8');
      if (writeFileIfChanged(full, rewritePins(before, pins)) && !touched.includes(path)) touched.push(path);
    }
    const devPath = CHANGELOG_DEV;
    const dev = existsSync(devPath) ? readFileSync(devPath, 'utf8') : undefined;
    const changelogBefore = existsSync(CHANGELOG) ? readFileSync(CHANGELOG, 'utf8') : '# Changelog\n';
    const moonkitLine = moonkitTarget ? `- moonkit ${curKit} → ${moonkitTarget}` : null;
    const archived = archiveChangelog({
      changelog: changelogBefore,
      dev,
      version,
      date: new Date().toISOString().slice(0, 10),
      moonkitLine,
    });
    if (archived.archived && writeFileIfChanged(CHANGELOG, archived.changelog)) touched.push('CHANGELOG.md');
    if (archived.devFileDeleted && existsSync(devPath)) {
      rmSync(devPath);
      touched.push('CHANGELOG.dev.md');
    }
    if (touched.length === 0) throw new ReleaseError('没有任何文件被写入 — 中止（版本已经等于目标版本？）');
    ok(`写入 ${touched.length} 个文件：${touched.join('、')}`);
  } else {
    step('阶段 2 · --resume：跳过写入（版本与 pin 已在上一次提交里）');
  }

  // Stage 3 · gates
  try {
    step('阶段 3 · 门禁');
    await runGates(plan, { record, skipNpmCheck, loggedIn });
  } catch (error) {
    if (touched.length > 0) rollbackWrittenFiles(touched);
    record('gates', 'fail', error.message.split('\n')[0]);
    throw new ReleaseError(
      `${error.message}\n已回滚本次写入（${touched.join('、')}）— 零残留，修好后重跑。`,
    );
  }

  // Stage 4 · commit + tags
  if (!resume) {
    step(`阶段 4 · 本地提交 + tag（v${version}${moonkitTag ? ` / ${moonkitTag}` : ''}）`);
    run('git', ['add', '--', ...touched]);
    const staged = gitOut(['diff', '--cached', '--name-only']).split('\n').filter(Boolean);
    if (staged.length === 0) throw new ReleaseError('git add 之后没有待提交内容 — 中止');
    run('git', ['commit', '-m', `chore(release): v${version}`]);
    run('git', ['tag', '-a', `v${version}`, '-m', `moonbaby ${version}`]);
    if (moonkitTarget) run('git', ['tag', '-a', `moonkit-v${moonkitTarget}`, '-m', `moonkit ${moonkitTarget}`]);
    ok(`release commit 与 tag 已就绪（只含：${staged.join('、')}）`);
  } else {
    step('阶段 4 · --resume：确认 release commit 与 tag');
    // A previous run may have published moonkit but failed before pushing its
    // tag. Recreate a missing tag on the already validated release commit.
    if (moonkitTag && !tagExists(moonkitTag)) {
      run('git', ['tag', '-a', moonkitTag, '-m', `moonkit ${curKit}`]);
      ok(`已补打 ${moonkitTag}`);
    }
    ok(`release tag 已就绪：v${version}${moonkitTag ? `、${moonkitTag}` : ''}`);
  }

  const gitHash = gitOut(['rev-parse', '--short=12', 'HEAD']);
  const gatesPath = writeGatesReport(
    buildGatesReport({
      version,
      moonkitVersion: moonkitTarget,
      gitHash,
      ranAt: new Date().toISOString(),
      // Until the operator confirms, nothing has been published. The report is
      // switched to execute only after the confirmation succeeds.
      mode: 'preview',
      skipped: skipNpmCheck ? { name: '--skip-npm-check', reason: skipNpmCheck } : null,
      checks,
    }),
  );

  if (prepareOnly) {
    console.log(`\n${C.yellow}--prepare-only：停在本地，尚未外发（mooncakes / npm / git push 都没有发生）${C.reset}`);
    note(`gates 报告：${gatesPath}`);
    console.log('回退本次发版（本地 commit + tag）：');
    for (const line of rollbackCommands({ version, moonkitTag })) {
      console.log(`  ${line}`);
    }
    console.log(`继续外发（不重新写入）：pnpm release --resume`);
    return;
  }

  // Stage 5 · final confirmation
  step('阶段 5 · 最后确认点');
  assertClean('确认点前');
  note(`gates 报告：${gatesPath}`);
  if (!loggedIn.ok) {
    throw new ReleaseError('moon 未登录 — 无法外发；先 `moon login` 再重跑（或用 --prepare-only 停在本地）');
  }
  const answerRaw = await ask(`输入目标 moonbaby 版本号 ${version} 以开始外发（其它任何输入都会中止）：`);
  const answer = answerRaw.trim();
  if (answer !== version) {
    throw new ReleaseError(
      `未确认目标版本号 — 已停在确认点，尚未外发。\n` +
        `本地 commit/tag 保留；回退：\n  ` +
        rollbackCommands({ version, moonkitTag }).join('\n  '),
    );
  }

  // Stage 6 · publish
  step('阶段 6 · 外发（不可逆）');
  assertClean('外发前');
  writeGatesReport(
    buildGatesReport({
      version,
      moonkitVersion: moonkitTarget,
      gitHash,
      ranAt: new Date().toISOString(),
      mode: 'execute',
      skipped: skipNpmCheck ? { name: '--skip-npm-check', reason: skipNpmCheck } : null,
      checks,
    }),
  );

  if (moonkitTarget) {
    const nowKit = await mooncakesLatest(MOONKIT_MODULE);
    if (nowKit.latest !== moonkitTarget) {
      console.log(`  ${C.dim}$ (cd moonkit && moon publish) → andares/moonkit@${moonkitTarget}${C.reset}`);
      run('moon', ['publish'], { cwd: join(ROOT, 'moonkit') });
    } else {
      ok(`andares/moonkit@${moonkitTarget} 已在 registry 上，跳过发布`);
    }
    const latest = await waitForMooncakesVersion(MOONKIT_MODULE, moonkitTarget);
    const pin = readPin(readFileSync(MOONBABY_MOD, 'utf8'), 'moonkit');
    const guardian = moonkitReadyForMoonbaby({ moonkitTarget, registryLatest: latest, moonbabyPin: pin });
    if (guardian) {
      record('moonkit-published', 'fail', guardian);
      throw new ReleaseError(`${guardian}\n已中止：moonbaby 未发布。修好后运行 pnpm release --resume 续发。`);
    }
    record('moonkit-published', 'pass', `andares/moonkit@${moonkitTarget} 已在 registry 确认；moonbaby pin = ${pin}`);
    ok(`andares/moonkit@${moonkitTarget} 已发布并确认`);
  }

  const nowBaby = await mooncakesLatest(MOONBABY_MODULE);
  if (nowBaby.latest !== version) {
    const dry = run('moon', ['publish', '--dry-run'], { cwd: join(ROOT, 'moonbaby'), allowFail: true });
    if (dry.status !== 0) {
      throw new ReleaseError('moonbaby 的 `moon publish --dry-run` 失败 — 中止（mooncakes 未发布 moonbaby）');
    }
    console.log(`  ${C.dim}$ (cd moonbaby && moon publish) → andares/moonbaby@${version}${C.reset}`);
    run('moon', ['publish'], { cwd: join(ROOT, 'moonbaby') });
    const latest = await waitForMooncakesVersion(MOONBABY_MODULE, version);
    if (latest !== version) {
      throw new ReleaseError(
        `andares/moonbaby@${version} 发布后未在 registry 确认（最新：${latest ?? '未发布'}）— 中止；修好后运行 pnpm release --resume`,
      );
    }
    record('moonbaby-published', 'pass', `andares/moonbaby@${version} 已发布并在 registry 确认`);
    ok(`andares/moonbaby@${version} 已发布并确认`);
  } else {
    ok(`andares/moonbaby@${version} 已在 registry 上，跳过发布`);
  }

  if (manual) {
    step('阶段 6 · --manual：mooncakes 已发完，剩余 npm 由崔总本机 2FA 直发');
    console.log(`  ${C.dim}$ tools/build_npm_package.sh${C.reset}`);
    run('bash', ['tools/build_npm_package.sh']);
    const steps = manualPublishSteps({
      version,
      branch,
      moonkitTag,
      npmAlreadyPublished: npmHasVersion,
    });
    if (npmHasVersion) note(`moonbaby@${version} 已在 npm 上，跳过 npm publish，只列剩余步骤。`);
    console.log(`\n${C.bold}接下来由您手动执行（脚本没有推分支/tag，也没有触发 publish.yml）：${C.reset}`);
    steps.forEach((line, index) => {
      console.log(`  ${index + 1}. ${line}`);
    });
    note('npm 首版直发同时完成建库；之后要转 CI staged 路径，见 docs/release.md 的 trusted publisher 配置。');
    note(`gates 报告：${gatesPath}`);
    return;
  }

  console.log(`  ${C.dim}$ git push origin ${branch} + refs/tags/v${version}${moonkitTag ? ` + refs/tags/${moonkitTag}` : ''}${C.reset}`);
  run('git', ['push', 'origin', branch]);
  run('git', ['push', 'origin', `refs/tags/v${version}`]);
  if (moonkitTag) run('git', ['push', 'origin', `refs/tags/${moonkitTag}`]);
  ok('分支与 tag 已推送（tag 触发 publish.yml）');

  // Stage 7 · wait
  step('阶段 7 · 等待 CI 与 npm 发布');
  if (noWait) {
    console.log(`${C.yellow}--no-wait：不等待。稍后自行确认：${C.reset}`);
    console.log(`  gh run list --workflow ci.yml --limit 1`);
    console.log(`  gh run list --workflow publish.yml --limit 1`);
    console.log(`  npm stage list ${NPM_NAME}    # 批准 staged 的 ${version}（2FA）`);
    console.log(`  npm view ${NPM_NAME}@${version} version`);
    return;
  }

  const sha = gitOut(['rev-parse', 'HEAD']);
  await waitForWorkflow('ci.yml', sha);
  await waitForWorkflow('publish.yml', sha);
  console.log(
    `\n${C.bold}已 staged：请在 ${C.reset}` +
      `npmjs.com 的 Staged Packages 页或 \`npm stage list ${NPM_NAME}\` 里批准 ${NPM_NAME}@${version}（2FA，批准前可 reject）`,
  );

  const published = await waitForNpmVersion(version);
  if (!published) {
    console.log(
      `${C.yellow}等待超时：${NPM_NAME}@${version} 还没公开。批准后自行确认：npm view ${NPM_NAME}@${version} version${C.reset}`,
    );
    return;
  }
  const rel = run('gh', ['release', 'create', `v${version}`, '--generate-notes'], { allowFail: true, capture: true });
  if (rel.status === 0) ok(`GitHub Release v${version} 已创建`);
  else warn(`GitHub Release 创建失败（best-effort）：${(rel.stderr || rel.stdout).trim()}`);

  console.log(`\n${C.green}${C.bold}✅ moonbaby ${plan.previousVersion} → ${version} 已发布${C.reset}`);
}

function warning(text) {
  warn(text);
}

function assertCleanSafe(what) {
  try {
    assertClean(what);
    return true;
  } catch (error) {
    if (error instanceof ReleaseError && error.message.startsWith('工作区不干净')) {
      console.error(`${C.red}${error.message}${C.reset}`);
      return false;
    }
    throw error;
  }
}

async function workflowRuns(file, sha) {
  const res = run(
    'gh',
    ['api', `repos/:owner/:repo/actions/workflows/${file}/runs?head_sha=${sha}&per_page=1`],
    { capture: true, allowFail: true },
  );
  if (res.status !== 0) return { error: res.stderr || res.stdout, run: null };
  try {
    const data = JSON.parse(res.stdout);
    return { error: null, run: Array.isArray(data.workflow_runs) ? (data.workflow_runs[0] ?? null) : null };
  } catch (error) {
    return { error: error.message, run: null };
  }
}

async function waitForWorkflow(file, sha, { timeoutMs = 15 * 60_000 } = {}) {
  const started = Date.now();
  let last = '';
  for (;;) {
    const { run: wf, error } = await workflowRuns(file, sha);
    if (error) {
      console.log(`  ${C.dim}${file}: 查询失败（${error.split('\n')[0]}），稍后重试${C.reset}`);
    } else if (!wf) {
      console.log(`  ${C.dim}${file}: 还没有该提交的运行（等待中）${C.reset}`);
    } else if (wf.status === 'completed') {
      if (wf.conclusion === 'success') {
        ok(`${file}: success — ${wf.html_url}`);
        return wf;
      }
      throw new ReleaseError(
        `${file}: 结论 ${wf.conclusion} — 拒绝继续发布：${wf.html_url}\n` +
          `修好后：pnpm release --resume（不 bump 版本）；tag 已推送、本地 commit 保留。`,
      );
    } else if (`${wf.status}` !== last) {
      last = `${wf.status}`;
      console.log(`  ${C.dim}${file}: ${wf.status} — ${wf.html_url}${C.reset}`);
    }
    if (Date.now() - started >= timeoutMs) {
      throw new ReleaseError(`等待 ${file} 结论超时（${Math.round(timeoutMs / 60000)} 分钟）`);
    }
    await sleep(10_000);
  }
}

async function waitForNpmVersion(version, { timeoutMs = 15 * 60_000 } = {}) {
  const started = Date.now();
  for (;;) {
    if (await npmExists(`/${version}`)) {
      ok(`${NPM_NAME}@${version} 已在 npm 上公开`);
      return true;
    }
    if (Date.now() - started >= timeoutMs) return false;
    await sleep(10_000);
  }
}

main().catch((error) => {
  const message = error instanceof ReleaseError ? error.message : (error?.stack ?? String(error));
  console.error(`\n${C.red}发版中止：${message}${C.reset}`);
  process.exit(1);
});
