#!/usr/bin/env node
/**
 * Publishes the moonbaby agent skill to the mooncakes skills registry.
 *
 *   pnpm release-skill [--dry-run]
 *
 * Deliberately separate from `pnpm release` (D8/D18): the skill has no npm
 * package and no git/tag of its own. It follows the current
 * `moonbaby/moon.mod` version, is never bumped here, and is skipped when that
 * version is already published. Never touches git.
 */
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { readMoonModVersion, ReleaseError } from './lib/release-core.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const SKILL_DIR = join(ROOT, 'skills/moonbaby');
const OWNER = 'andares';
const NAME = 'moonbaby';

const C = {
  reset: '\x1b[0m',
  dim: '\x1b[2m',
  bold: '\x1b[1m',
  red: '\x1b[31m',
  green: '\x1b[32m',
  yellow: '\x1b[33m',
};

function run(cmd, args, { capture = false, allowFail = false } = {}) {
  const res = spawnSync(cmd, args, {
    cwd: ROOT,
    stdio: capture ? 'pipe' : 'inherit',
    encoding: 'utf8',
    timeout: 15 * 60_000,
  });
  if (res.error) throw new ReleaseError(`${cmd} 执行失败：${res.error.message}`);
  if (res.status !== 0 && !allowFail) {
    const tail = capture ? (res.stderr || res.stdout || '').trim() : '';
    throw new ReleaseError(`${cmd} ${args.join(' ')} 退出码 ${res.status}${tail ? `\n${tail}` : ''}`);
  }
  return { status: res.status, stdout: (res.stdout || '').trim(), stderr: (res.stderr || '').trim() };
}

function credentialsPath() {
  const home = process.env.MOON_HOME || join(homedir(), '.moon');
  return join(home, 'credentials.json');
}

function publishedVersions() {
  const res = run('moonx', ['moonbit-community/skills', 'list', '--json'], { capture: true, allowFail: true });
  if (res.status !== 0) {
    throw new ReleaseError(`moonx moonbit-community/skills list --json 失败：${(res.stderr || res.stdout).trim()}`);
  }
  let list;
  try {
    list = JSON.parse(res.stdout);
  } catch (error) {
    throw new ReleaseError(`skills list --json 不是合法 JSON：${error.message}`);
  }
  if (!Array.isArray(list)) return [];
  return list
    .filter((item) => item && item.owner === OWNER && item.name === NAME && typeof item.version === 'string')
    .map((item) => item.version);
}

function main() {
  const args = process.argv.slice(2).filter((arg) => arg !== '--');
  const dryRun = args.includes('--dry-run');
  for (const arg of args) {
    if (arg !== '--dry-run') throw new ReleaseError(`未知参数：${arg}（用法：pnpm release-skill [--dry-run]）`);
  }

  const version = readMoonModVersion(readFileSync(join(ROOT, 'moonbaby/moon.mod'), 'utf8'));
  console.log(`${C.bold}skill ${OWNER}/${NAME}@${version}${C.reset}（版本跟随 moonbaby/moon.mod，不 bump、不动 git）`);

  if (!existsSync(credentialsPath())) {
    throw new ReleaseError(
      `moon 未登录（找不到 ${credentialsPath()}）— 先 \`moon login\`，否则发布会在上传阶段失败。`,
    );
  }

  const existing = publishedVersions();
  if (existing.includes(version)) {
    console.log(`${C.yellow}${OWNER}/${NAME}@${version} 已在 skills registry 上 — 跳过（技能版本号不可覆盖，要发新版先升 moonbaby 版本）${C.reset}`);
    return;
  }
  console.log(`  ${C.dim}已发布版本：${existing.length ? existing.join(', ') : '（无）'}${C.reset}`);

  console.log(`  ${C.dim}$ tools/check_skill_package.sh${C.reset}`);
  run('bash', ['tools/check_skill_package.sh']);

  if (dryRun) {
    console.log(
      `${C.yellow}--dry-run：只打印计划，没有发布${C.reset}\n` +
        `  会执行：moonx moonbit-community/skills publish ${SKILL_DIR} --version ${version}`,
    );
    return;
  }

  console.log(`  ${C.dim}$ moonx moonbit-community/skills publish ./skills/moonbaby --version ${version}${C.reset}`);
  run('moonx', ['moonbit-community/skills', 'publish', './skills/moonbaby', '--version', version]);
  console.log(`${C.green}✓ skill ${OWNER}/${NAME}@${version} 已发布${C.reset}`);
  console.log(`  ${C.dim}装：scripts/install-skills.sh [target]${C.reset}`);
}

try {
  main();
} catch (error) {
  const message = error instanceof ReleaseError ? error.message : (error?.stack ?? String(error));
  console.error(`\n${C.red}release-skill 中止：${message}${C.reset}`);
  process.exit(1);
}
