# Releases

Agent reference; read the relevant sections for the work at hand.
See [repository instructions](../AGENTS.md) for policy.

## Changelog and releases

[CHANGELOG.md](../CHANGELOG.md) records changes under `Unreleased` until a release is prepared.
Contribution rules are documented in [AGENTS.md](../AGENTS.md#documentation).

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/)
for new commits, for example `fix(updater): repair tap fetches` or
`feat(search): add filters`. The default release command reads full commit
messages since the latest reachable `vMAJOR.MINOR.PATCH` tag, which must match
`VERSION`, and chooses the highest applicable bump:

- `fix` and `perf`: patch.
- `feat`: minor.
- A `!` after the type/scope, or a `BREAKING CHANGE:` / `BREAKING-CHANGE:` footer:
  major for `1.x` and later; minor during `0.x` development.
- Other types (`docs`, `chore`, `test`, `ci`, etc.): no automatic release unless
  marked as breaking. If no releasable commits exist, the command exits without
  changing files or creating a commit/tag.

Legacy messages are reported and ignored for version selection; their changes
remain in the changelog. New commit messages must follow the convention.
Dry runs use local tags and committed history without fetching. Actual release
preparation fetches tags first. Changelog entries still require human review.

From a clean `main` checkout, preview a release:

```sh
make release ARGS=--dry-run
```

Create and publish the release in one command, or prepare it locally only:

```sh
make release
# Or, to inspect the commit before pushing:
make release ARGS=--no-publish
```

Use `BUMP=auto` explicitly if desired, or override with `BUMP=patch`, `BUMP=minor`,
`BUMP=major`, or an explicit `BUMP=1.2.3` version (for example, a maintenance-only release).
The command checks Git state and existing tags, fetches `origin/main`, and runs
lightweight version/changelog self-checks, then prepares the release commit and tag.
It does not run tests or load models. Unless `--no-publish` is given, it then builds
the release app and CLI locally (`make packaging`), checks bundled runtime
compatibility and signatures, and verifies the archive before anything is pushed.
Run relevant development checks explicitly before releasing: `make tests`,
`make tests-release`, and `make tests-runtime` remain available. Run `make evals`
separately when evaluating model quality, and review its artifacts under the
stage skills. See [the backlog
tasks](../backlog/tasks) for outstanding acceptance checks.

After checks pass, the command bumps `VERSION`, moves Unreleased entries into a
dated release section, adds the packaging entry, updates comparison links, and
creates a `chore(release): CaptainsLog <version>` commit and annotated tag.
With `--no-publish`, inspect the commit; publish later with
`make release-publish VERSION=<version>` from the tagged commit.

Publishing, in order: build the archive, push `main` and the tag atomically, create
the GitHub release with the changelog notes and the archive, update `Casks/captainslog.rb`
(committed and pushed to `main`), and publish the cask to `vnglst/homebrew-tap`.
It needs `gh` authenticated with push access to both repositories. If a step fails,
fix the cause and rerun `make release-publish`; finished steps are skipped, an archive that is
already uploaded is reused (its checksum never changes), and the cask checksum comes from the uploaded archive. Test the
published install/upgrade before announcing the release. There are no GitHub workflows,
so nothing rebuilds or replaces the archive after publication.
See [ADR-024](../docs/0024-separate-release-publication-from-development-checks.md)
and [ADR-033](../docs/0033-build-and-publish-releases-entirely-locally.md), which supersedes it, for the release publication decision.

Release-tooling tests use Swift and Git:

```sh
make tests-release
make release-notes VERSION=0.1.2
make release-check BASE=<base-commit> HEAD=<head-commit>
```
