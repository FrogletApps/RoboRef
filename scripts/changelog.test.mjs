import { afterEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  FRAGMENT_FILENAME_REGEX,
  checkFragments,
  createFragment,
  formatDatePrefix,
  generateFragmentFilename,
  insertReleaseIntoChangelog,
  listFragments,
  parseStageArgs,
  releaseChangelog,
  shouldStageForBuild,
  stageUnreleasedChangelog,
  validateFragmentContent,
  validateFragmentFilename,
} from './changelog.mjs';

const tempDirs = [];

function makeTempDir() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'roboref-changelog-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe('listFragments', () => {
  it('ignores README.md, dotfiles, and non-markdown files and sorts lexicographically', () => {
    const dir = makeTempDir();
    fs.writeFileSync(path.join(dir, 'README.md'), '# Docs\n');
    fs.writeFileSync(path.join(dir, 'readme.MD'), '# Docs\n');
    fs.writeFileSync(path.join(dir, '.hidden.md'), '- **Hidden**: skip\n');
    fs.writeFileSync(path.join(dir, 'notes.txt'), '- **Txt**: skip\n');
    fs.writeFileSync(path.join(dir, 'z-last.md'), '- **Last**: item\n');
    fs.writeFileSync(path.join(dir, 'a-first.md'), '- **First**: item\n');
    fs.writeFileSync(path.join(dir, 'B-middle.md'), '- **Middle**: item\n');
    fs.mkdirSync(path.join(dir, 'subdir.md'));

    const files = listFragments(dir);
    assert.deepEqual(files, ['B-middle.md', 'a-first.md', 'z-last.md']);
  });
});

describe('validateFragmentFilename and generators', () => {
  it('accepts valid YYYY.M.D-<4chars>.md filenames and rejects invalid ones', () => {
    assert.equal(validateFragmentFilename('2026.12.19-a7k3.md').valid, true);
    assert.equal(validateFragmentFilename('2026.8.3-0z9a.md').valid, true);

    const invalidNames = [
      'my-feature.md',
      '2026.08.03-a7k3.md',
      '2026.12.19-abc.md',
      '2026.12.19-abcde.md',
      '2026.12.19-A7K3.md',
      '2026.13.1-a7k3.md',
      '2026.12.32-a7k3.md',
      '2026.12.0-a7k3.md',
    ];
    for (const name of invalidNames) {
      const result = validateFragmentFilename(name);
      assert.equal(result.valid, false, `Expected ${name} to be rejected`);
      assert.ok(result.error.includes('YYYY.M.D-<4 lowercase alphanumeric chars>.md'));
    }
  });

  it('generates unpadded CalVer date prefixes and retries on filename collision', () => {
    const dir = makeTempDir();
    const fixedDate = new Date(2026, 7, 3); // August 3, 2026
    assert.equal(formatDatePrefix(fixedDate), '2026.8.3');

    // First call returns [0, 0, 0, 0] -> "0000"; second call returns [10, 11, 12, 13] -> "abcd".
    let callCount = 0;
    const mockRandomBytes = () => {
      callCount += 1;
      return callCount === 1 ? Buffer.from([0, 0, 0, 0]) : Buffer.from([10, 11, 12, 13]);
    };

    fs.writeFileSync(path.join(dir, '2026.8.3-0000.md'), '- **Existing**: Taken.\n');

    const filename = generateFragmentFilename({
      fragmentsDir: dir,
      date: fixedDate,
      randomBytesFn: mockRandomBytes,
    });

    assert.equal(filename, '2026.8.3-abcd.md');
    assert.equal(callCount, 2);
    assert.match(filename, FRAGMENT_FILENAME_REGEX);
  });

  it('createFragment writes valid files with custom or default entry and rejects headings', () => {
    const dir = makeTempDir();
    const fixedDate = new Date(2026, 11, 19);

    const custom = createFragment({
      fragmentsDir: dir,
      entry: '- **Header**: Unified page headers.',
      date: fixedDate,
      randomBytesFn: () => Buffer.from([10, 7, 20, 3]), // a7k3
    });
    assert.equal(custom.filename, '2026.12.19-a7k3.md');
    assert.equal(fs.readFileSync(custom.fullPath, 'utf8'), '- **Header**: Unified page headers.\n');

    const templated = createFragment({
      fragmentsDir: dir,
      date: fixedDate,
      randomBytesFn: () => Buffer.from([1, 2, 3, 4]), // 1234
    });
    assert.equal(templated.filename, '2026.12.19-1234.md');
    assert.equal(fs.readFileSync(templated.fullPath, 'utf8'), '- **Topic**: Brief summary.\n');

    const prefixed = createFragment({
      fragmentsDir: dir,
      entry: '**Auto Bullet**: Added leading dash.',
      date: fixedDate,
      randomBytesFn: () => Buffer.from([5, 6, 7, 8]), // 5678
    });
    assert.equal(
      fs.readFileSync(prefixed.fullPath, 'utf8'),
      '- **Auto Bullet**: Added leading dash.\n'
    );

    assert.throws(
      () =>
        createFragment({
          fragmentsDir: dir,
          entry: '## 2026.12.19+395',
          date: fixedDate,
          randomBytesFn: () => Buffer.from([9, 9, 9, 9]),
        }),
      /markdown headings are not allowed/
    );
  });
});

describe('validateFragmentContent', () => {
  it('accepts single bullet, multiple bullets, and indented sub-bullets', () => {
    const single = validateFragmentContent('- **Feature**: Added thing.\n', 'single.md');
    assert.equal(single.valid, true);
    assert.deepEqual(single.lines, ['- **Feature**: Added thing.']);

    const multi = validateFragmentContent(
      '\uFEFF\n- **One**: First change.\n  - Sub-item detail.\n- **Two**: Second change.\n\n',
      'multi.md'
    );
    assert.equal(multi.valid, true);
    assert.deepEqual(multi.lines, [
      '- **One**: First change.',
      '  - Sub-item detail.',
      '- **Two**: Second change.',
    ]);
  });

  it('rejects empty content, headings, and non-bullet top-level lines', () => {
    const empty = validateFragmentContent('   \n\n  ', 'empty.md');
    assert.equal(empty.valid, false);
    assert.ok(empty.errors.some((e) => e.includes('empty')));

    const heading = validateFragmentContent('## 2026.12.19+395\n- **Item**: Test.\n', 'heading.md');
    assert.equal(heading.valid, false);
    assert.ok(heading.errors.some((e) => e.includes('headings')));

    const plain = validateFragmentContent('Added a feature without a bullet.\n', 'plain.md');
    assert.equal(plain.valid, false);
    assert.ok(plain.errors.some((e) => e.includes('start with "- "')));
  });
});

describe('insertReleaseIntoChangelog', () => {
  it('inserts a new section under # Change Log while preserving CRLF line endings', () => {
    const existing = [
      '# Change Log',
      '',
      '## 2026.12.15+390',
      '',
      '- **Old**: Previous item.',
      '',
    ].join('\r\n');

    const updated = insertReleaseIntoChangelog(existing, '2026.12.19+395', [
      '- **New**: First new item.',
    ]);

    const expected = [
      '# Change Log',
      '',
      '## 2026.12.19+395',
      '',
      '- **New**: First new item.',
      '',
      '## 2026.12.15+390',
      '',
      '- **Old**: Previous item.',
      '',
    ].join('\r\n');

    assert.equal(updated, expected);
  });

  it('inserts a new section under # Change Log while preserving LF line endings', () => {
    const existing = '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Previous item.\n';

    const updated = insertReleaseIntoChangelog(existing, '2026.12.19+395', [
      '- **New**: First new item.',
    ]);

    assert.equal(
      updated,
      '# Change Log\n\n## 2026.12.19+395\n\n- **New**: First new item.\n\n## 2026.12.15+390\n\n- **Old**: Previous item.\n'
    );
  });

  it('appends bullets to the existing top section without duplicating the heading', () => {
    const existing = [
      '# Change Log',
      '',
      '## 2026.12.19+395',
      '',
      '- **Existing**: Already present.',
      '',
      '## 2026.12.15+390',
      '',
      '- **Old**: Previous item.',
      '',
    ].join('\n');

    const updated = insertReleaseIntoChangelog(existing, '2026.12.19+395', [
      '- **Added**: Second item.',
      '- **Another**: Third item.',
    ]);

    assert.equal(
      updated,
      [
        '# Change Log',
        '',
        '## 2026.12.19+395',
        '',
        '- **Existing**: Already present.',
        '- **Added**: Second item.',
        '- **Another**: Third item.',
        '',
        '## 2026.12.15+390',
        '',
        '- **Old**: Previous item.',
        '',
      ].join('\n')
    );
  });
});

describe('releaseChangelog and checkFragments', () => {
  it('dryRun leaves changeLog.md and fragment files untouched', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    fs.mkdirSync(fragmentsDir);

    const originalChangelog = '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n';
    fs.writeFileSync(changelogPath, originalChangelog);
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **Feat**: Something new.\n');

    const result = releaseChangelog({
      fragmentsDir,
      changelogPath,
      version: '2026.12.19+395',
      dryRun: true,
    });

    assert.equal(result.changed, true);
    assert.equal(result.fragmentCount, 1);
    assert.equal(fs.readFileSync(changelogPath, 'utf8'), originalChangelog);
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-a1b2.md')), true);
  });

  it('keep updates changeLog.md and retains fragment files', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    fs.mkdirSync(fragmentsDir);

    fs.writeFileSync(changelogPath, '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n');
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **Feat**: Kept entry.\n');

    const result = releaseChangelog({
      fragmentsDir,
      changelogPath,
      version: '2026.12.19+395',
      keep: true,
    });

    assert.equal(result.changed, true);
    assert.ok(fs.readFileSync(changelogPath, 'utf8').includes('- **Feat**: Kept entry.'));
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-a1b2.md')), true);
  });

  it('updates changeLog.md, deletes consumed fragments, and preserves README.md', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    fs.mkdirSync(fragmentsDir);

    fs.writeFileSync(changelogPath, '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n');
    fs.writeFileSync(path.join(fragmentsDir, 'README.md'), '# Keep me\n');
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **A**: First.\n');
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-c3d4.md'), '- **B**: Second.\n');

    const result = releaseChangelog({
      fragmentsDir,
      changelogPath,
      version: '2026.12.19+395',
    });

    assert.equal(result.changed, true);
    assert.equal(result.fragmentCount, 2);
    assert.equal(
      fs.readFileSync(changelogPath, 'utf8'),
      '# Change Log\n\n## 2026.12.19+395\n\n- **A**: First.\n- **B**: Second.\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n'
    );
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-a1b2.md')), false);
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-c3d4.md')), false);
    assert.equal(fs.existsSync(path.join(fragmentsDir, 'README.md')), true);
  });

  it('is a clean no-op when only README.md exists', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    fs.mkdirSync(fragmentsDir);
    fs.writeFileSync(path.join(fragmentsDir, 'README.md'), '# Docs\n');

    const result = releaseChangelog({
      fragmentsDir,
      changelogPath,
      version: '2026.12.19+395',
    });

    assert.equal(result.changed, false);
    assert.equal(result.fragmentCount, 0);
    assert.equal(result.version, null);
    assert.equal(fs.existsSync(changelogPath), false);
  });

  it('checkFragments reports errors for invalid filenames and contents and blocks release', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    fs.mkdirSync(fragmentsDir);

    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **Good**: Valid bullet.\n');
    assert.equal(checkFragments({ fragmentsDir }).ok, true);

    fs.writeFileSync(path.join(fragmentsDir, 'feature-slug.md'), '- **Misnamed**: Valid bullet.\n');
    const misnamed = checkFragments({ fragmentsDir });
    assert.equal(misnamed.ok, false);
    assert.equal(misnamed.errors.length, 1);
    assert.ok(misnamed.errors[0].includes('feature-slug.md'));
    assert.throws(
      () => releaseChangelog({ fragmentsDir, changelogPath, version: '2026.12.19+395' }),
      /Invalid changelog fragments/
    );
    assert.equal(fs.existsSync(changelogPath), false);

    fs.unlinkSync(path.join(fragmentsDir, 'feature-slug.md'));
    fs.writeFileSync(
      path.join(fragmentsDir, '2026.12.19-c3d4.md'),
      '## 2026.12.19+1\nNot a bullet\n'
    );
    const failed = checkFragments({ fragmentsDir });
    assert.equal(failed.ok, false);
    assert.equal(failed.errors.length, 2);
  });
});

describe('stageUnreleasedChangelog', () => {
  it('writes staged unreleased file without modifying changeLog.md or deleting fragments', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    const unreleasedPath = path.join(root, 'generated', 'unreleasedChangeLog.md');
    fs.mkdirSync(fragmentsDir);

    const originalChangelog = '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n';
    fs.writeFileSync(changelogPath, originalChangelog);
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **One**: First pending.\n');
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-c3d4.md'), '- **Two**: Second pending.\n');

    const result = stageUnreleasedChangelog({ fragmentsDir, unreleasedPath });

    assert.equal(result.staged, true);
    assert.equal(result.removed, false);
    assert.equal(result.fragmentCount, 2);
    assert.equal(
      fs.readFileSync(unreleasedPath, 'utf8'),
      '- **One**: First pending.\n- **Two**: Second pending.\n'
    );
    assert.equal(fs.readFileSync(changelogPath, 'utf8'), originalChangelog);
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-a1b2.md')), true);
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-c3d4.md')), true);
  });

  it('removes existing staged file when no fragments exist (only README.md)', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const unreleasedPath = path.join(root, 'generated', 'unreleasedChangeLog.md');
    fs.mkdirSync(fragmentsDir);
    fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
    fs.writeFileSync(path.join(fragmentsDir, 'README.md'), '# Docs\n');
    fs.writeFileSync(unreleasedPath, '- **Stale**: Old preview.\n');

    const result = stageUnreleasedChangelog({ fragmentsDir, unreleasedPath });

    assert.equal(result.staged, false);
    assert.equal(result.removed, true);
    assert.equal(result.fragmentCount, 0);
    assert.equal(fs.existsSync(unreleasedPath), false);
  });

  it('clears existing staged file when clear is true even if fragments exist', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const unreleasedPath = path.join(root, 'generated', 'unreleasedChangeLog.md');
    fs.mkdirSync(fragmentsDir);
    fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **One**: Pending.\n');
    fs.writeFileSync(unreleasedPath, '- **One**: Pending.\n');

    const result = stageUnreleasedChangelog({ fragmentsDir, unreleasedPath, clear: true });

    assert.equal(result.staged, false);
    assert.equal(result.removed, true);
    assert.equal(fs.existsSync(unreleasedPath), false);
    assert.equal(fs.existsSync(path.join(fragmentsDir, '2026.12.19-a1b2.md')), true);
  });

  it('rejects invalid or misnamed fragments without writing staged file', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const unreleasedPath = path.join(root, 'generated', 'unreleasedChangeLog.md');
    fs.mkdirSync(fragmentsDir);
    fs.writeFileSync(path.join(fragmentsDir, 'bad-name.md'), '- **Bad**: Wrong filename.\n');

    assert.throws(
      () => stageUnreleasedChangelog({ fragmentsDir, unreleasedPath }),
      /Invalid changelog fragments/
    );
    assert.equal(fs.existsSync(unreleasedPath), false);
  });

  it('releaseChangelog deletes stale staged file on real release and keeps it on dryRun', () => {
    const root = makeTempDir();
    const fragmentsDir = path.join(root, 'changelog.d');
    const changelogPath = path.join(root, 'changeLog.md');
    const unreleasedPath = path.join(root, 'generated', 'unreleasedChangeLog.md');
    fs.mkdirSync(fragmentsDir);
    fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
    fs.writeFileSync(changelogPath, '# Change Log\n\n## 2026.12.15+390\n\n- **Old**: Entry.\n');
    fs.writeFileSync(path.join(fragmentsDir, '2026.12.19-a1b2.md'), '- **New**: Entry.\n');
    fs.writeFileSync(unreleasedPath, '- **New**: Entry.\n');

    releaseChangelog({
      fragmentsDir,
      changelogPath,
      unreleasedPath,
      version: '2026.12.19+395',
      dryRun: true,
    });
    assert.equal(fs.existsSync(unreleasedPath), true);

    releaseChangelog({
      fragmentsDir,
      changelogPath,
      unreleasedPath,
      version: '2026.12.19+395',
    });
    assert.equal(fs.existsSync(unreleasedPath), false);
  });
});

describe('shouldStageForBuild and stage --target CLI', () => {
  it('clears staged fragments for default and --release builds across store and web targets', () => {
    for (const target of ['ipa', 'ios', 'appbundle', 'aab', 'web', 'apk']) {
      assert.equal(shouldStageForBuild({ target, args: [] }), false, target);
      assert.equal(shouldStageForBuild({ target, args: ['--release'] }), false, `${target} --release`);
    }
  });

  it('clears staged fragments for explicit production APP_ENV even with --debug or --profile', () => {
    for (const env of ['live', 'prod', 'production', 'LIVE', ' Production ']) {
      assert.equal(
        shouldStageForBuild({
          target: 'ipa',
          args: ['--debug', `--dart-define=APP_ENV=${env}`],
        }),
        false
      );
      assert.equal(
        shouldStageForBuild({
          target: 'appbundle',
          args: ['--profile', '--dart-define', `APP_ENV=${env}`],
        }),
        false
      );
    }
  });

  it('stages fragments for explicit local/dev/test/staging APP_ENV and --debug/--profile modes', () => {
    for (const env of ['local', 'dev', 'development', 'test', 'staging', 'TEST']) {
      assert.equal(
        shouldStageForBuild({
          target: 'web',
          args: [`--dart-define=APP_ENV=${env}`],
        }),
        true,
        `APP_ENV=${env}`
      );
      assert.equal(
        shouldStageForBuild({
          target: 'appbundle',
          args: ['--dart-define', `APP_ENV=${env}`],
        }),
        true,
        `separate APP_ENV=${env}`
      );
    }

    assert.equal(shouldStageForBuild({ target: 'ipa', args: ['--debug'] }), true);
    assert.equal(shouldStageForBuild({ target: 'apk', args: ['--profile'] }), true);
  });

  it('respects last-one-wins ordering for repeated APP_ENV and mode flags', () => {
    assert.equal(
      shouldStageForBuild({
        target: 'web',
        args: ['--dart-define=APP_ENV=test', '--dart-define=APP_ENV=live'],
      }),
      false
    );
    assert.equal(
      shouldStageForBuild({
        target: 'web',
        args: ['--dart-define=APP_ENV=live', '--dart-define=APP_ENV=test'],
      }),
      true
    );
    assert.equal(
      shouldStageForBuild({
        target: 'apk',
        args: ['--debug', '--release'],
      }),
      false
    );
    assert.equal(
      shouldStageForBuild({
        target: 'apk',
        args: ['--release', '--profile'],
      }),
      true
    );
  });

  it('parseStageArgs parses --target, --clear, and forwarded build args after --', () => {
    const parsed = parseStageArgs([
      '--target',
      'web',
      '--',
      '--dart-define=APP_ENV=test',
      '--obfuscate',
    ]);
    assert.equal(parsed.target, 'web');
    assert.equal(parsed.clear, false);
    assert.deepEqual(parsed.buildArgs, ['--dart-define=APP_ENV=test', '--obfuscate']);

    const parsedEq = parseStageArgs(['--target=ipa', '--clear']);
    assert.equal(parsedEq.target, 'ipa');
    assert.equal(parsedEq.clear, true);
    assert.deepEqual(parsedEq.buildArgs, []);

    assert.throws(() => parseStageArgs(['--target']), /Missing value for --target/);
    assert.throws(() => parseStageArgs(['--target', '--']), /Missing value for --target/);
    assert.throws(() => parseStageArgs(['--target=']), /Missing value for --target/);
    assert.throws(() => parseStageArgs(['--unknown']), /Unknown option/);
  });

  it('CLI stage --target clears release targets and stages test targets', () => {
    const scriptDir = path.dirname(fileURLToPath(import.meta.url));
    const scriptPath = path.join(scriptDir, 'changelog.mjs');
    const repoRoot = path.resolve(scriptDir, '..');
    const unreleasedPath = path.join(repoRoot, 'app', 'assets', 'generated', 'unreleasedChangeLog.md');
    const hadExisting = fs.existsSync(unreleasedPath);
    const existingContent = hadExisting ? fs.readFileSync(unreleasedPath) : null;

    const runStage = (...args) =>
      execFileSync(process.execPath, [scriptPath, 'stage', ...args], {
        cwd: repoRoot,
        encoding: 'utf8',
      });

    try {
      for (const targetArgs of [
        ['--target', 'ipa'],
        ['--target', 'appbundle'],
        ['--target', 'web'],
        ['--target', 'web', '--', '--dart-define=APP_ENV=live'],
      ]) {
        fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
        fs.writeFileSync(unreleasedPath, '- **Stale**: Should be cleared.\n', 'utf8');
        runStage(...targetArgs);
        assert.equal(
          fs.existsSync(unreleasedPath),
          false,
          `Expected ${targetArgs.join(' ')} to clear staged unreleased file`
        );
      }

      const pendingFiles = listFragments(path.join(repoRoot, 'changelog.d'));
      if (pendingFiles.length > 0) {
        runStage('--target', 'web', '--', '--dart-define=APP_ENV=test');
        assert.equal(
          fs.existsSync(unreleasedPath),
          true,
          'Expected APP_ENV=test to stage pending fragments'
        );
      }
    } finally {
      if (hadExisting && existingContent !== null) {
        fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
        fs.writeFileSync(unreleasedPath, existingContent);
      } else if (fs.existsSync(unreleasedPath)) {
        fs.unlinkSync(unreleasedPath);
      }
    }
  });
});
