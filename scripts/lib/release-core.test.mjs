import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  archiveChangelog,
  assertPublishableVersion,
  buildGatesReport,
  manualPublishSteps,
  moonkitChanged,
  moonkitReadyForMoonbaby,
  moonkitTagForRelease,
  nextVersion,
  normalizeMoonModVersion,
  npmPrecheckProblem,
  parseArgs,
  readMoonModVersion,
  readPin,
  rewritePins,
  rollbackCommands,
  writeMoonModVersion,
} from './release-core.mjs';

function rejects(fn, pattern) {
  assert.throws(fn, (error) => {
    assert.match(error.message, pattern);
    return true;
  });
}

test('parseArgs accepts patch/minor with flags', () => {
  const { bump, flags, skipNpmCheck } = parseArgs(['patch', '--dry-run', '--prepare-only', '--no-wait']);
  assert.equal(bump, 'patch');
  assert.deepEqual([...flags].sort(), ['--dry-run', '--no-wait', '--prepare-only']);
  assert.equal(skipNpmCheck, null);
});

test('parseArgs rejects major with the < 1.0.0 explanation', () => {
  rejects(() => parseArgs(['major']), /不支持 major：MoonBit 1\.0 之前/);
});

test('parseArgs rejects unknown flags and missing/extra bumps', () => {
  rejects(() => parseArgs(['patch', '--nope']), /未知参数：--nope/);
  rejects(() => parseArgs([]), /用法：pnpm release/);
  rejects(() => parseArgs(['patch', 'minor']), /用法：pnpm release/);
  rejects(() => parseArgs(['0.2.0']), /版本位必须是 patch 或 minor/);
});

test('parseArgs handles --manual / --no-wait exclusion and --skip-npm-check reason', () => {
  rejects(() => parseArgs(['minor', '--manual', '--no-wait']), /--manual 与 --no-wait 不能同时用/);
  rejects(() => parseArgs(['patch', '--skip-npm-check=']), /必须带理由/);
  const { bump, flags, skipNpmCheck } = parseArgs(['minor', '--manual', '--skip-npm-check=offline']);
  assert.equal(bump, 'minor');
  assert.ok(flags.has('--manual'));
  assert.equal(skipNpmCheck, 'offline');
});

test('parseArgs --resume takes no bump and no --prepare-only', () => {
  rejects(() => parseArgs(['--resume', 'patch']), /--resume 不接受版本位/);
  rejects(() => parseArgs(['--resume', '--prepare-only']), /--resume 不能和 --prepare-only/);
  const parsed = parseArgs(['--resume', '--no-wait']);
  assert.equal(parsed.bump, null);
  assert.ok(/^\d+\.\d+\.\d+$/.test(parsed.version));
});

test('nextVersion bumps x.y.z and refuses major', () => {
  assert.equal(nextVersion('0.1.0', 'patch'), '0.1.1');
  assert.equal(nextVersion('0.1.9', 'minor'), '0.2.0');
  rejects(() => nextVersion('0.1.0', 'major'), /不支持 major/);
  rejects(() => nextVersion('v0.1', 'patch'), /不是 x\.y\.z/);
});

test('assertPublishableVersion blocks >= 1.0.0', () => {
  assert.equal(assertPublishableVersion('0.9.9'), '0.9.9');
  rejects(() => assertPublishableVersion('1.0.0'), />= 1\.0\.0/);
  rejects(() => assertPublishableVersion('bad'), /不是 x\.y\.z/);
});

test('readMoonModVersion / writeMoonModVersion keep the manifest intact', () => {
  const mod = 'name = "andares/moonbaby"\n\nversion = "0.1.0"\n\nreadme = "README.mbt.md"\n\nimport {\n  "andares/moonkit@0.1.0",\n}\n';
  assert.equal(readMoonModVersion(mod), '0.1.0');
  const bumped = writeMoonModVersion(mod, '0.2.0');
  assert.equal(readMoonModVersion(bumped), '0.2.0');
  assert.equal(bumped, mod.replace('version = "0.1.0"', 'version = "0.2.0"'));
  rejects(() => readMoonModVersion('name = "x"'), /找不到 version/);
});

test('rewritePins rewrites only the requested module pins', () => {
  const mod = 'import {\n  "andares/moonbaby@0.1.0",\n  "andares/moonkit@0.1.0",\n  "andares/moonbaby-demo-support@0.1.0",\n}\n';
  const next = rewritePins(mod, { moonbaby: '0.2.0' });
  assert.ok(next.includes('"andares/moonbaby@0.2.0"'));
  assert.ok(next.includes('"andares/moonkit@0.1.0"'));
  assert.ok(next.includes('"andares/moonbaby-demo-support@0.1.0"'));
  const both = rewritePins(mod, { moonbaby: '0.2.0', moonkit: '0.3.0' });
  assert.ok(both.includes('"andares/moonkit@0.3.0"'));
});

test('readPin reads a dependency pin version', () => {
  const mod = 'import {\n  "andares/moonkit@0.1.0",\n}\n';
  assert.equal(readPin(mod, 'moonkit'), '0.1.0');
  assert.equal(readPin(mod, 'moonbaby'), null);
  assert.equal(readPin('import {\n  "andares/moonkit@0.1.0-rc.1",\n}\n', 'moonkit'), null);
});

test('normalizeMoonModVersion ignores only the version line', () => {
  const a = 'name = "andares/moonkit"\nversion = "0.1.0"\ndescription = "x"\n';
  const b = 'name = "andares/moonkit"\nversion = "0.9.9"\ndescription = "x"\n';
  const c = 'name = "andares/moonkit"\nversion = "0.1.0"\ndescription = "y"\n';
  assert.equal(normalizeMoonModVersion(a), normalizeMoonModVersion(b));
  assert.notEqual(normalizeMoonModVersion(a), normalizeMoonModVersion(c));
});

test('moonkitChanged: no baseline, no changes, version-only change, real change', () => {
  assert.equal(moonkitChanged({ baseTag: null }).changed, true);
  assert.equal(moonkitChanged({ baseTag: 'moonkit-v0.1.0', changedFiles: [] }).changed, false);

  const base = 'name = "andares/moonkit"\n\nversion = "0.1.0"\n\ndescription = "x"\n';
  const versionOnly = 'name = "andares/moonkit"\n\nversion = "0.1.1"\n\ndescription = "x"\n';
  const descChanged = 'name = "andares/moonkit"\n\nversion = "0.1.0"\n\ndescription = "y"\n';

  assert.equal(
    moonkitChanged({ baseTag: 'moonkit-v0.1.0', changedFiles: ['moonkit/moon.mod'], baseModText: base, headModText: versionOnly })
      .changed,
    false,
  );
  assert.equal(
    moonkitChanged({ baseTag: 'moonkit-v0.1.0', changedFiles: ['moonkit/moon.mod'], baseModText: base, headModText: descChanged })
      .changed,
    true,
  );
  assert.equal(
    moonkitChanged({ baseTag: 'moonkit-v0.1.0', changedFiles: ['moonkit/js/js.mbt'], baseModText: base, headModText: base })
      .changed,
    true,
  );
});

test('moonkitTagForRelease keeps the tag when resume skips the publish', () => {
  assert.equal(moonkitTagForRelease({ target: '0.1.1', resume: false, current: '0.1.0', hasTag: () => false }), 'moonkit-v0.1.1');
  assert.equal(moonkitTagForRelease({ target: null, resume: true, current: '0.1.1', hasTag: () => true }), 'moonkit-v0.1.1');
  assert.equal(moonkitTagForRelease({ target: null, resume: true, current: '0.1.1', hasTag: () => false }), null);
  assert.equal(moonkitTagForRelease({ target: null, resume: false, current: '0.1.1', hasTag: () => true }), null);
});

test('archiveChangelog inserts the newest section after the heading anchor', () => {
  const dev = '# Deferred entries\n\n> 开发期条目\n\n- 新增 pnpm release\n- 修复 pin\n';
  const bare = '# Changelog\n\n<!-- note -->\n';
  const first = archiveChangelog({ changelog: bare, dev, version: '0.1.0', date: '2027-01-02' });
  assert.equal(first.archived, true);
  assert.equal(first.devFileDeleted, true);
  assert.equal(first.entries, 2);
  assert.equal(first.changelog, '# Changelog\n\n## 0.1.0 (2027-01-02)\n\n- 新增 pnpm release\n- 修复 pin\n\n<!-- note -->\n');

  const withSection = '# Changelog\n\n## 0.1.0 (2027-01-02)\n\n- old\n';
  const second = archiveChangelog({ changelog: withSection, dev, version: '0.1.1', date: '2027-01-03' });
  assert.equal(second.changelog, '# Changelog\n\n## 0.1.1 (2027-01-03)\n\n- 新增 pnpm release\n- 修复 pin\n\n## 0.1.0 (2027-01-02)\n\n- old\n');
});

test('archiveChangelog skips when there is nothing to archive, adds the moonkit line', () => {
  const changelog = '# Changelog\n';
  const nothing = archiveChangelog({ changelog, dev: '# only headings\n\n> and notes\n', version: '0.1.1', date: '2027-01-03' });
  assert.equal(nothing.archived, false);
  assert.equal(nothing.devFileDeleted, false);
  assert.equal(nothing.changelog, changelog);
  assert.equal(archiveChangelog({ changelog, dev: undefined, version: '0.1.1', date: '2027-01-03' }).archived, false);

  const withMoonkit = archiveChangelog({
    changelog,
    dev: '- item\n',
    version: '0.1.1',
    date: '2027-01-03',
    moonkitLine: '- moonkit 0.1.0 → 0.1.1',
  });
  assert.ok(withMoonkit.changelog.includes('- item\n\n- moonkit 0.1.0 → 0.1.1\n'));
  rejects(() => archiveChangelog({ changelog: '# no anchor\n', dev: '- x\n', version: '0.1.1', date: '2027-01-03' }), /缺少 "# Changelog" 标题锚点/);
});

test('moonkitReadyForMoonbaby enforces the publish order and the pin', () => {
  assert.equal(moonkitReadyForMoonbaby({ moonkitTarget: '0.1.1', registryLatest: '0.1.1', moonbabyPin: '0.1.1' }), null);
  assert.match(
    moonkitReadyForMoonbaby({ moonkitTarget: '0.1.1', registryLatest: '0.1.0', moonbabyPin: '0.1.1' }),
    /尚未在 mooncakes registry 确认/,
  );
  assert.match(
    moonkitReadyForMoonbaby({ moonkitTarget: '0.1.1', registryLatest: '0.1.1', moonbabyPin: '0.1.0' }),
    /与 moonkit 目标版本 0\.1\.1 不一致/,
  );
});

test('buildGatesReport / rollbackCommands / manualPublishSteps shapes', () => {
  const report = buildGatesReport({
    version: '0.1.1',
    moonkitVersion: '0.1.1',
    gitHash: 'abc123',
    ranAt: '2027-01-02T00:00:00.000Z',
    mode: 'preview',
    skipped: { name: '--skip-npm-check', reason: 'offline' },
    checks: [{ name: 'working-tree', status: 'pass', detail: 'clean' }],
  });
  assert.deepEqual(Object.keys(report), ['version', 'moonkitVersion', 'gitHash', 'ranAt', 'mode', 'skipped', 'checks']);
  assert.equal(report.mode, 'preview');

  assert.deepEqual(rollbackCommands({ version: '0.1.1' }), ['git reset --hard HEAD~1', 'git tag -d v0.1.1']);
  assert.deepEqual(rollbackCommands({ version: '0.1.1', moonkitTag: 'moonkit-v0.1.1' }), [
    'git reset --hard HEAD~1',
    'git tag -d v0.1.1',
    'git tag -d moonkit-v0.1.1',
  ]);

  const steps = manualPublishSteps({ version: '0.1.1', branch: 'master', moonkitTag: 'moonkit-v0.1.1' });
  assert.match(steps[0], /npm publish --access public/);
  assert.match(steps[1], /git push origin master refs\/tags\/v0\.1\.1 refs\/tags\/moonkit-v0\.1\.1/);
  assert.match(steps[2], /gh release create v0\.1\.1 --generate-notes/);

  const resumed = manualPublishSteps({ version: '0.1.1', branch: 'master', npmAlreadyPublished: true });
  assert.equal(resumed.length, 2);
  assert.ok(!resumed.some((line) => line.includes('npm publish')));
});

test('npmPrecheckProblem rejects foreign ownership and duplicate versions', () => {
  const base = { packageExists: false, maintainers: [], version: '0.1.1', versionExists: false, resume: false };
  assert.equal(npmPrecheckProblem(base), null);
  assert.equal(npmPrecheckProblem({ ...base, packageExists: true, maintainers: ['andares'] }), null);
  assert.match(
    npmPrecheckProblem({ ...base, packageExists: true, maintainers: ['somebody-else'] }),
    /maintainers 不含 andares/,
  );
  assert.match(
    npmPrecheckProblem({ ...base, packageExists: true, maintainers: [] }),
    /maintainers 不含 andares/,
  );
  assert.match(npmPrecheckProblem({ ...base, versionExists: true }), /已存在 moonbaby@0\.1\.1/);
  assert.equal(npmPrecheckProblem({ ...base, versionExists: true, resume: true }), null);
});
