# ADR-033: Build and publish releases entirely locally

**Status**: Accepted
**Date**: 2026-12-03
**Supersedes**: [ADR-024](0024-separate-release-publication-from-development-checks.md)

## Context

ADR-024 kept tag-driven publication: pushing a release tag started a GitHub Actions workflow that built and published the release.

## Decision

From now on releases are built entirely locally. `make release` builds the release archive on this Mac, pushes the release commit and tag, creates the GitHub release, and updates the cask and Homebrew tap. `make release-publish` retries publication for an existing tag. The GitHub workflows are removed.

## Consequences

Publishing no longer depends on GitHub runners. A release needs this Mac and an authenticated `gh`. The version, changelog and tag checks of ADR-024 still apply; they run in `make release` before anything is published.
