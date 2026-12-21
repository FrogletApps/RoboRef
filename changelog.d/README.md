# Changelog Fragments (`changelog.d/`)

To prevent merge conflicts in `app/assets/changeLog.md`, feature and bugfix branches should **not** edit `app/assets/changeLog.md` directly. Instead, add a fragment file named `YYYY.M.D-<4chars>.md` (current date in CalVer format + 4 random lowercase alphanumeric characters, e.g. `changelog.d/2026.12.19-a7k3.md`) in this directory for each user-facing change.

## Adding a Fragment

The easiest way is to run:

```bash
npm run changelog:new -- "- **Topic**: Brief user-facing summary."
```

Or run `npm run changelog:new` without arguments to create a template file, or create `changelog.d/YYYY.M.D-<4chars>.md` manually containing one or more markdown bullets matching the style of `app/assets/changeLog.md`:

```markdown
- **Topic**: Brief user-facing summary.
```

Rules:
- Filename must match `YYYY.M.D-<4chars>.md` using the current unpadded CalVer date and 4 random lowercase alphanumeric characters (`a-z`, `0-9`), e.g. `2026.12.19-a7k3.md`.
- Do **not** include `## ` version headings — the release script stamps the real `YYYY.M.D+<commit_count>` version automatically.
- Top-level non-empty lines must start with `- ` (indented continuation lines or sub-bullets starting with 2+ spaces are allowed).
- This `README.md` file (and dotfiles starting with `.`) are ignored by the compiler.
- Keep entries as simple, short, and non-technical as possible—write in plain language for referees and omit implementation details (e.g., `- Fixed bug: Sometimes icons wouldn't load correctly`).

## Commands

Run from the repository root:

- `npm run changelog:new` — create a new `YYYY.M.D-<4chars>.md` fragment file (optionally pass the entry text after `--`).
- `npm run changelog:check` — validate both the filename format and bullet formatting of all pending fragment files.
- `npm run changelog:stage` — stage pending fragments into the gitignored `app/assets/generated/unreleasedChangeLog.md` so local/dev builds display them under an **Unreleased** card in the app without editing `app/assets/changeLog.md` (pass `-- --clear` to remove it).
- `npm run changelog:preview` — preview how pending fragments will be inserted into `app/assets/changeLog.md` without modifying files.
- `npm run changelog:release` — compile pending fragments into the `## Unreleased` section at the top of `app/assets/changeLog.md` (or pass `-- --version <ver>` to stamp a specific version), remove consumed fragment files, and clear any staged unreleased file.
- `npm run changelog:stamp` — replace a top `## Unreleased` heading in `app/assets/changeLog.md` with the current CalVer date and git commit count build number (`YYYY.M.D+<commit_count>`).

`scripts/build.ps1` and `scripts/build.sh` skip all changelog checks on iOS builds (`ipa`/`ios`) because the in-app Change Log is not present on iOS. For non-iOS builds, they clear staged unreleased fragments for release/production builds, automatically replace a top `## Unreleased` heading in `app/assets/changeLog.md` with `YYYY.M.D+<buildNumber>` for live/default Web and Android AAB (`appbundle`/`aab`) builds, and stage pending fragments for local/test (`APP_ENV=local|dev|test|staging`) or `--debug`/`--profile` builds. An additional runtime guard in `AppEnvironment.production` ensures production builds never display unreleased entries. Pending fragments are automatically validated on pull requests and assembled into `## Unreleased` in `app/assets/changeLog.md` when merged to `main` (or manually via `npm run changelog:release`).
