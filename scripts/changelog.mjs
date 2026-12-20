import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(SCRIPT_DIR, '..');
const DEFAULT_FRAGMENTS_DIR = path.join(REPO_ROOT, 'changelog.d');
const DEFAULT_CHANGELOG_PATH = path.join(REPO_ROOT, 'app', 'assets', 'changeLog.md');
const DEFAULT_UNRELEASED_PATH = path.join(
  REPO_ROOT,
  'app',
  'assets',
  'generated',
  'unreleasedChangeLog.md'
);
const RANDOM_ID_ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz';

export const FRAGMENT_FILENAME_REGEX =
  /^\d{4}\.(?:[1-9]|1[0-2])\.(?:[1-9]|[12]\d|3[01])-[a-z0-9]{4}\.md$/;

/**
 * Lists valid candidate fragment filenames in deterministic code-point order.
 * Excludes non-`.md` files, dotfiles, and `README.md` (case-insensitive).
 */
export function listFragments(fragmentsDir) {
  if (!fs.existsSync(fragmentsDir)) {
    return [];
  }

  return fs
    .readdirSync(fragmentsDir, { withFileTypes: true })
    .filter((entry) => {
      if (!entry.isFile()) return false;
      const name = entry.name;
      if (name.startsWith('.')) return false;
      if (!name.toLowerCase().endsWith('.md')) return false;
      if (name.toLowerCase() === 'readme.md') return false;
      return true;
    })
    .map((entry) => entry.name)
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

/**
 * Validates the contents of a single changelog fragment file.
 */
export function validateFragmentContent(content, filename = 'fragment.md') {
  const normalized = content.replace(/^\uFEFF/, '');
  const rawLines = normalized.split(/\r?\n/).map((line) => line.trimEnd());

  let start = 0;
  let end = rawLines.length;
  while (start < end && rawLines[start].trim() === '') start += 1;
  while (end > start && rawLines[end - 1].trim() === '') end -= 1;

  const lines = rawLines.slice(start, end);
  const errors = [];

  if (lines.length === 0) {
    errors.push(`${filename}: fragment is empty.`);
    return { valid: false, errors, lines };
  }

  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const lineNo = start + i + 1;
    const trimmed = line.trim();
    if (trimmed === '') continue;

    if (/^#{1,6}\s+/.test(trimmed)) {
      errors.push(
        `${filename}:${lineNo}: markdown headings are not allowed in fragments (remove "${trimmed}").`
      );
      continue;
    }

    const isIndented = /^ {2,}\S/.test(line);
    if (!isIndented && !line.startsWith('- ')) {
      errors.push(
        `${filename}:${lineNo}: top-level lines must start with "- " (got "${trimmed}").`
      );
    }
  }

  return { valid: errors.length === 0, errors, lines };
}

/**
 * Formats a Date as unpadded CalVer `YYYY.M.D` (matching `scripts/build.ps1` and `scripts/build.sh`).
 */
export function formatDatePrefix(date = new Date()) {
  return `${date.getFullYear()}.${date.getMonth() + 1}.${date.getDate()}`;
}

/**
 * Validates that a fragment filename matches `YYYY.M.D-<4 lowercase alphanumeric chars>.md`.
 */
export function validateFragmentFilename(filename) {
  if (FRAGMENT_FILENAME_REGEX.test(filename)) {
    return { valid: true };
  }
  return {
    valid: false,
    error: `${filename}: filename must match YYYY.M.D-<4 lowercase alphanumeric chars>.md (e.g. 2026.12.19-a7k3.md).`,
  };
}

/**
 * Generates a random lowercase alphanumeric string without modulo bias.
 */
export function generateRandomId(length = 4, randomBytesFn = crypto.randomBytes) {
  const maxByte = Math.floor(256 / RANDOM_ID_ALPHABET.length) * RANDOM_ID_ALPHABET.length; // 252
  let id = '';
  while (id.length < length) {
    const bytes = randomBytesFn(Math.max(length - id.length, 8));
    for (let i = 0; i < bytes.length && id.length < length; i += 1) {
      const byte = bytes[i];
      if (byte < maxByte) {
        id += RANDOM_ID_ALPHABET[byte % RANDOM_ID_ALPHABET.length];
      }
    }
  }
  return id;
}

/**
 * Generates a unique `YYYY.M.D-<4chars>.md` filename that does not already exist in `fragmentsDir`.
 */
export function generateFragmentFilename({
  fragmentsDir = DEFAULT_FRAGMENTS_DIR,
  date = new Date(),
  randomBytesFn = crypto.randomBytes,
} = {}) {
  const prefix = formatDatePrefix(date);
  for (let attempt = 0; attempt < 32; attempt += 1) {
    const filename = `${prefix}-${generateRandomId(4, randomBytesFn)}.md`;
    if (!fs.existsSync(path.join(fragmentsDir, filename))) {
      return filename;
    }
  }
  throw new Error(`Could not generate a unique fragment filename in ${fragmentsDir} after 32 attempts.`);
}

/**
 * Creates a new `YYYY.M.D-<4chars>.md` fragment file inside `fragmentsDir`.
 */
export function createFragment({
  fragmentsDir = DEFAULT_FRAGMENTS_DIR,
  entry,
  date = new Date(),
  randomBytesFn = crypto.randomBytes,
} = {}) {
  const filename = generateFragmentFilename({ fragmentsDir, date, randomBytesFn });
  let content;
  if (typeof entry === 'string' && entry.trim() !== '') {
    const trimmed = entry.trim();
    content = trimmed.startsWith('#') || trimmed.startsWith('- ') ? trimmed : `- ${trimmed}`;
  } else {
    content = '- **Topic**: Brief summary.';
  }

  const validation = validateFragmentContent(content, filename);
  if (!validation.valid) {
    const err = new Error(validation.errors.join('\n'));
    err.code = 'INVALID_FRAGMENT';
    err.errors = validation.errors;
    throw err;
  }

  const finalContent = `${content.trimEnd()}\n`;
  const fullPath = path.join(fragmentsDir, filename);
  fs.mkdirSync(fragmentsDir, { recursive: true });
  fs.writeFileSync(fullPath, finalContent, 'utf8');

  return { filename, fullPath, content: finalContent };
}

/**
 * Computes the default CalVer version (`YYYY.M.D+<commit_count>`), matching
 * `scripts/build.ps1` and `scripts/build.sh`.
 */
export function computeDefaultVersion({ cwd = REPO_ROOT, date = new Date() } = {}) {
  const versionName = formatDatePrefix(date);
  let buildNumber = '1';
  try {
    const output = execFileSync('git', ['rev-list', '--count', 'HEAD'], {
      cwd,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
    if (output) {
      buildNumber = output;
    }
  } catch {
    buildNumber = '1';
  }
  return `${versionName}+${buildNumber}`;
}

/**
 * Inserts or appends bullet lines into the changelog markdown while preserving
 * the file's detected line ending (`\r\n` or `\n`).
 */
export function insertReleaseIntoChangelog(existingMarkdown, version, bulletLines) {
  const eol = existingMarkdown.includes('\r\n') ? '\r\n' : '\n';
  const normalized = existingMarkdown.replace(/\r\n/g, '\n');
  const lines = normalized.length === 0 ? [] : normalized.split('\n');

  while (lines.length > 0 && lines[lines.length - 1] === '') {
    lines.pop();
  }

  const firstReleaseIdx = lines.findIndex((line) => /^##\s+/.test(line.trim()));

  let resultLines;

  if (firstReleaseIdx === -1) {
    const topHeadingIdx = lines.findIndex((line) => /^#\s+/.test(line.trim()));
    if (topHeadingIdx === -1) {
      const header = lines.length > 0 ? [...lines, ''] : ['# Change Log', ''];
      resultLines = [...header, `## ${version}`, '', ...bulletLines];
    } else {
      const before = lines.slice(0, topHeadingIdx + 1);
      const after = lines.slice(topHeadingIdx + 1);
      while (after.length > 0 && after[0].trim() === '') after.shift();
      while (after.length > 0 && after[after.length - 1].trim() === '') after.pop();
      resultLines =
        after.length > 0
          ? [...before, ...after, '', `## ${version}`, '', ...bulletLines]
          : [...before, '', `## ${version}`, '', ...bulletLines];
    }
  } else {
    const existingTopVersion = lines[firstReleaseIdx].trim().replace(/^##\s+/, '').trim();

    if (existingTopVersion === version) {
      let nextReleaseIdx = -1;
      for (let i = firstReleaseIdx + 1; i < lines.length; i += 1) {
        if (/^##\s+/.test(lines[i].trim())) {
          nextReleaseIdx = i;
          break;
        }
      }

      if (nextReleaseIdx === -1) {
        const trimmedEnd = [...lines];
        while (trimmedEnd.length > firstReleaseIdx + 1 && trimmedEnd[trimmedEnd.length - 1].trim() === '') {
          trimmedEnd.pop();
        }
        resultLines = [...trimmedEnd, ...bulletLines];
      } else {
        const beforeNext = lines.slice(0, nextReleaseIdx);
        while (beforeNext.length > firstReleaseIdx + 1 && beforeNext[beforeNext.length - 1].trim() === '') {
          beforeNext.pop();
        }
        const fromNext = lines.slice(nextReleaseIdx);
        resultLines = [...beforeNext, ...bulletLines, '', ...fromNext];
      }
    } else {
      const before = lines.slice(0, firstReleaseIdx);
      while (before.length > 0 && before[before.length - 1].trim() === '') {
        before.pop();
      }
      const fromFirstRelease = lines.slice(firstReleaseIdx);
      if (before.length > 0) {
        resultLines = [...before, '', `## ${version}`, '', ...bulletLines, '', ...fromFirstRelease];
      } else {
        resultLines = ['# Change Log', '', `## ${version}`, '', ...bulletLines, '', ...fromFirstRelease];
      }
    }
  }

  return `${resultLines.join(eol)}${eol}`;
}

/**
 * Validates all pending fragment files in `fragmentsDir`.
 */
export function checkFragments({ fragmentsDir = DEFAULT_FRAGMENTS_DIR } = {}) {
  const files = listFragments(fragmentsDir);
  const errors = [];
  const entries = [];

  for (const file of files) {
    const filenameCheck = validateFragmentFilename(file);
    const fullPath = path.join(fragmentsDir, file);
    const content = fs.readFileSync(fullPath, 'utf8');
    const contentCheck = validateFragmentContent(content, file);
    if (!filenameCheck.valid) {
      errors.push(filenameCheck.error);
    }
    if (!contentCheck.valid) {
      errors.push(...contentCheck.errors);
    }
    if (filenameCheck.valid && contentCheck.valid) {
      entries.push({ file, fullPath, lines: contentCheck.lines });
    }
  }

  return {
    ok: errors.length === 0,
    fragmentCount: files.length,
    errors,
    entries,
  };
}

/**
 * Determines whether unreleased changelog fragments should be staged for a Flutter build,
 * mirroring `resolveAppEnvironment` in `app/lib/core/utils/sku_utils.dart`.
 *
 * Defaults to clearing (returning `false`) for release/store builds (`ipa`, `ios`, `appbundle`,
 * `aab`, `web`, `apk`, etc.) unless an explicit non-production `APP_ENV` or `--debug`/`--profile`
 * mode flag is passed.
 */
export function shouldStageForBuild({ target = '', args = [] } = {}) {
  let appEnv = null;
  let buildMode = 'release';

  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (typeof arg !== 'string') continue;

    if (arg.startsWith('--dart-define=')) {
      const def = arg.slice('--dart-define='.length);
      if (def.startsWith('APP_ENV=')) {
        appEnv = def.slice('APP_ENV='.length).trim().toLowerCase();
      }
      continue;
    }

    if (arg === '--dart-define') {
      const next = args[i + 1];
      if (typeof next === 'string') {
        if (next.startsWith('APP_ENV=')) {
          appEnv = next.slice('APP_ENV='.length).trim().toLowerCase();
        }
        i += 1;
      }
      continue;
    }

    if (arg === '--debug' || arg === '--profile' || arg === '--release') {
      buildMode = arg.slice(2);
    }
  }

  // 1. Explicit APP_ENV takes precedence.
  if (appEnv !== null && appEnv !== '') {
    if (appEnv === 'live' || appEnv === 'prod' || appEnv === 'production') {
      return false;
    }
    if (
      appEnv === 'local' ||
      appEnv === 'dev' ||
      appEnv === 'development' ||
      appEnv === 'test' ||
      appEnv === 'staging'
    ) {
      return true;
    }
  }

  // 2. Debug and profile builds stage unreleased previews.
  if (buildMode === 'debug' || buildMode === 'profile') {
    return true;
  }

  // 3. Default/release builds (including ipa, ios, appbundle, aab, web, apk) clear staged entries.
  void target;
  return false;
}

/**
 * Compiles pending fragments into a gitignored staged asset for local/dev preview
 * without modifying `app/assets/changeLog.md` or deleting fragments.
 * Pass `clear: true` (or have zero pending fragments) to remove any existing staged file.
 */
export function stageUnreleasedChangelog({
  fragmentsDir = DEFAULT_FRAGMENTS_DIR,
  unreleasedPath = DEFAULT_UNRELEASED_PATH,
  clear = false,
} = {}) {
  const removeIfExists = () => {
    if (fs.existsSync(unreleasedPath)) {
      fs.unlinkSync(unreleasedPath);
      return true;
    }
    return false;
  };

  if (clear) {
    return {
      staged: false,
      removed: removeIfExists(),
      fragmentCount: 0,
      files: [],
    };
  }

  const files = listFragments(fragmentsDir);
  if (files.length === 0) {
    return {
      staged: false,
      removed: removeIfExists(),
      fragmentCount: 0,
      files: [],
    };
  }

  const check = checkFragments({ fragmentsDir });
  if (!check.ok) {
    const err = new Error(`Invalid changelog fragments:\n${check.errors.map((e) => `  - ${e}`).join('\n')}`);
    err.code = 'INVALID_FRAGMENTS';
    err.errors = check.errors;
    throw err;
  }

  const content = `${check.entries.flatMap((entry) => entry.lines).join('\n')}\n`;
  fs.mkdirSync(path.dirname(unreleasedPath), { recursive: true });
  fs.writeFileSync(unreleasedPath, content, 'utf8');

  return {
    staged: true,
    removed: false,
    fragmentCount: files.length,
    files,
    content,
  };
}

/**
 * Compiles pending fragments into `changelogPath` and optionally deletes consumed files.
 */
export function releaseChangelog({
  fragmentsDir = DEFAULT_FRAGMENTS_DIR,
  changelogPath = DEFAULT_CHANGELOG_PATH,
  unreleasedPath,
  version,
  dryRun = false,
  keep = false,
  cwd = REPO_ROOT,
} = {}) {
  const files = listFragments(fragmentsDir);
  if (files.length === 0) {
    return {
      changed: false,
      fragmentCount: 0,
      version: null,
      files: [],
    };
  }

  const check = checkFragments({ fragmentsDir });
  if (!check.ok) {
    const err = new Error(`Invalid changelog fragments:\n${check.errors.map((e) => `  - ${e}`).join('\n')}`);
    err.code = 'INVALID_FRAGMENTS';
    err.errors = check.errors;
    throw err;
  }

  const bulletLines = check.entries.flatMap((entry) => entry.lines);
  const targetVersion = version || computeDefaultVersion({ cwd });
  const existingMarkdown = fs.existsSync(changelogPath) ? fs.readFileSync(changelogPath, 'utf8') : '';
  const updatedContent = insertReleaseIntoChangelog(existingMarkdown, targetVersion, bulletLines);

  if (!dryRun) {
    fs.mkdirSync(path.dirname(changelogPath), { recursive: true });
    fs.writeFileSync(changelogPath, updatedContent, 'utf8');
    if (!keep) {
      for (const entry of check.entries) {
        fs.unlinkSync(entry.fullPath);
      }
      const effectiveUnreleasedPath =
        unreleasedPath ??
        (path.resolve(changelogPath) === path.resolve(DEFAULT_CHANGELOG_PATH)
          ? DEFAULT_UNRELEASED_PATH
          : null);
      if (effectiveUnreleasedPath && fs.existsSync(effectiveUnreleasedPath)) {
        fs.unlinkSync(effectiveUnreleasedPath);
      }
    }
  }

  return {
    changed: true,
    fragmentCount: files.length,
    version: targetVersion,
    files,
    content: updatedContent,
  };
}

function printHelp() {
  console.log(
    [
      'Usage:',
      '  node scripts/changelog.mjs new [entry...]',
      '  node scripts/changelog.mjs check',
      '  node scripts/changelog.mjs stage [--clear] [--target <target> [-- <build-args...>]]',
      '  node scripts/changelog.mjs release [--version <ver>] [--dry-run] [--keep]',
      '  node scripts/changelog.mjs --help',
      '',
      'Commands:',
      '  new      Create a new fragment named YYYY.M.D-<4chars>.md in changelog.d/.',
      '  check    Validate all pending fragment filenames and contents in changelog.d/.',
      '  stage    Write pending fragments to app/assets/generated/unreleasedChangeLog.md for dev builds.',
      '  release  Compile fragments into app/assets/changeLog.md.',
      '',
      'Options:',
      '  --clear                Remove the staged unreleased changelog file (stage command).',
      '  --target <target>      Evaluate Flutter build target/args to decide stage vs. clear (stage command).',
      '  -- <build-args...>     Flutter build arguments forwarded when using --target.',
      '  --version <ver>        Override the release heading (default: YYYY.M.D+<git_commit_count>).',
      '  --dry-run              Print the resulting release notes without modifying files.',
      '  --keep                 Keep fragment files after updating changeLog.md.',
    ].join('\n')
  );
}

export function parseStageArgs(args) {
  let clear = false;
  let target;
  const buildArgs = [];

  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (arg === '--') {
      buildArgs.push(...args.slice(i + 1));
      break;
    } else if (arg === '--clear') {
      clear = true;
    } else if (arg === '--target') {
      const next = args[i + 1];
      if (!next || next === '--') {
        throw new Error('Missing value for --target.');
      }
      target = next;
      i += 1;
    } else if (arg.startsWith('--target=')) {
      target = arg.slice('--target='.length);
      if (!target) {
        throw new Error('Missing value for --target.');
      }
    } else if (arg === '--help' || arg === '-h') {
      return { help: true, clear: false, target: undefined, buildArgs: [] };
    } else {
      throw new Error(`Unknown option: ${arg}`);
    }
  }

  return { clear, target, buildArgs, help: false };
}

function parseReleaseArgs(args) {
  let version;
  let dryRun = false;
  let keep = false;

  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (arg === '--dry-run') {
      dryRun = true;
    } else if (arg === '--keep') {
      keep = true;
    } else if (arg === '--version') {
      const next = args[i + 1];
      if (!next) {
        throw new Error('Missing value for --version.');
      }
      version = next.trim();
      i += 1;
    } else if (arg.startsWith('--version=')) {
      version = arg.slice('--version='.length).trim();
      if (!version) {
        throw new Error('Missing value for --version.');
      }
    } else if (arg === '--help' || arg === '-h') {
      return { help: true };
    } else {
      throw new Error(`Unknown option: ${arg}`);
    }
  }

  return { version, dryRun, keep, help: false };
}

function runCli(argv) {
  const [command, ...rest] = argv;

  if (!command || command === '--help' || command === '-h' || command === 'help') {
    printHelp();
    return 0;
  }

  if (command === 'new') {
    if (rest.includes('--help') || rest.includes('-h')) {
      printHelp();
      return 0;
    }
    const entry = rest.length > 0 ? rest.join(' ') : undefined;
    const created = createFragment({ entry });
    const relativePath = path.relative(REPO_ROOT, created.fullPath).replace(/\\/g, '/');
    console.log(`Created ${relativePath}`);
    return 0;
  }

  if (command === 'check') {
    const result = checkFragments();
    if (!result.ok) {
      console.error('Changelog fragment check failed:');
      for (const error of result.errors) {
        console.error(`  - ${error}`);
      }
      return 1;
    }
    console.log(`Changelog fragments valid (${result.fragmentCount} pending).`);
    return 0;
  }

  if (command === 'stage') {
    const options = parseStageArgs(rest);
    if (options.help) {
      printHelp();
      return 0;
    }

    const shouldClear =
      options.clear ||
      (options.target !== undefined &&
        !shouldStageForBuild({ target: options.target, args: options.buildArgs }));

    const result = stageUnreleasedChangelog({ clear: shouldClear });
    if (shouldClear) {
      console.log(
        result.removed
          ? 'Cleared staged unreleased changelog.'
          : 'No staged unreleased changelog to clear.'
      );
      return 0;
    }

    if (result.staged) {
      console.log(
        `Staged ${result.fragmentCount} pending changelog fragment(s) into app/assets/generated/unreleasedChangeLog.md.`
      );
    } else if (result.removed) {
      console.log('No pending changelog fragments. Cleared staged unreleased changelog.');
    } else {
      console.log('No pending changelog fragments.');
    }
    return 0;
  }

  if (command === 'release') {
    const options = parseReleaseArgs(rest);
    if (options.help) {
      printHelp();
      return 0;
    }

    const result = releaseChangelog({
      version: options.version,
      dryRun: options.dryRun,
      keep: options.keep,
    });

    if (!result.changed) {
      console.log('No pending changelog fragments.');
      return 0;
    }

    if (options.dryRun) {
      console.log(
        `[dry-run] Would compile ${result.fragmentCount} fragment(s) into ## ${result.version}:`
      );
      for (const file of result.files) {
        console.log(`  - ${file}`);
      }
      console.log('\n--- Preview ---');
      console.log(result.content);
      return 0;
    }

    console.log(
      `Compiled ${result.fragmentCount} fragment(s) into app/assets/changeLog.md under ## ${result.version}` +
        (options.keep ? ' (kept fragments).' : '.')
    );
    return 0;
  }

  console.error(`Unknown command: ${command}\n`);
  printHelp();
  return 1;
}

if (
  process.argv[1] &&
  path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url))
) {
  try {
    const exitCode = runCli(process.argv.slice(2));
    process.exitCode = exitCode;
  } catch (err) {
    console.error(err instanceof Error ? err.message : String(err));
    process.exitCode = 1;
  }
}
