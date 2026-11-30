# Releasing

Releases are published to pub.dev by GitHub Actions when a `vX.Y.Z` tag is
pushed (`.github/workflows/publish.yml`). `tool/release.dart` prepares
everything in one step:

```bash
make release-dry               # preview version + CHANGELOG entry
make release-patch             # 0.3.0 -> 0.3.1, publish
make release-minor             # 0.3.0 -> 0.4.0, publish
make release-major             # 0.3.0 -> 1.0.0, publish
make release VERSION=1.2.3     # specific version, publish
```

The targets call `dart run tool/release.dart <patch|minor|major|X.Y.Z> --push`
(use the script directly for the other options). `make help` lists every
target, including `make check` (analyze + test).

It:

1. bumps `version:` in `pubspec.yaml`;
2. writes the `CHANGELOG.md` entry from the commit messages since the last
   `v*` tag, grouped by [Conventional Commits](https://www.conventionalcommits.org)
   type (`feat:`, `fix:`, `perf:`, `refactor:`, `docs:`, others; `feat!:` or a
   `BREAKING CHANGE` footer → **Breaking changes**);
3. runs `flutter analyze --no-fatal-infos` and `flutter test` (reverting the
   changes if they fail; skip with `--skip-checks`);
4. commits `chore: release X.Y.Z` and creates the annotated tag `vX.Y.Z`;
5. with `--push`, pushes the branch and the tag, which starts the publish
   workflow.

Without `--push` it prints the two `git push` commands to run.

Tips:

* Write commit subjects as `feat: ...` / `fix: ...` so the changelog groups
  them; they become the bullet points.
* Want to polish the text? Run without `--push`, then
  `git commit --amend` after editing `CHANGELOG.md`, and move the tag with
  `git tag -fa vX.Y.Z -m "..."` before pushing.
* The working tree must be clean (`--allow-dirty` to override).
