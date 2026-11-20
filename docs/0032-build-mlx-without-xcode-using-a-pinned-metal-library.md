# ADR-032: Build MLX without Xcode using a pinned Metal library

**Status**: Accepted

**Date**: 2026-11-20

**Related**: [ADR-031](0031-transcribe-with-voxtral-and-keep-qwen-for-cleanup.md), [ADR-022](0022-package-the-pinned-native-runtime-without-homebrew-libraries.md)

## Context

Voxtral needs MLX. MLX normally needs Xcode to build its GPU code, but CaptainsLog builds with the Command Line Tools only.

## Decision

Keep a copy of MLX in the repository that skips building the GPU code. Use the ready-made GPU code from Apple's official MLX release of the same version instead. The build downloads it, checks that it is exactly the expected file, and adds it to the app.

## Consequences

Building still works without Xcode. MLX and its GPU code must always be upgraded together. The app becomes about 214 MB larger. Version and checksum details are in `Vendor/README.md`.
