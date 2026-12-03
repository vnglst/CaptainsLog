---
id: TASK-119
title: Recording with AirPods crashes the app
status: Verify
assignee: []
created_date: '2026-11-27T18:28:54Z'
updated_date: '2026-12-03T17:56:26Z'
labels:
  - bug
dependencies: []
ordinal: 112000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Starting a recording with AirPods as input device crashes the app (uncaught NSException 'com.apple.coreaudio.avfaudio': Failed to create tap due to format mismatch, <AVAudioFormat 1 ch, 48000 Hz, Float32>). Thrown in AVRecorderAudioEngine.installTap via Recorder.record. A 28-byte m4a without audio is left in audio/.

Repro steps:
1. Connect AirPods and select them as input device in the record dock.
2. Press Record (or ⌘R).
3. The app terminates immediately (exit 134).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Recording with AirPods works.
- [ ] #2 If the input format still mismatches, the app shows an error instead of crashing and leaves no empty m4a.
<!-- AC:END -->
