---
id: TASK-118
title: Delete processing outputs per stage
status: Verify
assignee: []
created_date: '2026-11-27T17:04:09Z'
updated_date: '2026-11-27T18:06:37Z'
labels: []
dependencies: []
ordinal: 106000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Delete processing outputs should also be possible per stage. Deleting results from a stage, for instance categorize, deletes that stage and all stages that come after. This allows me to keep the transcriptions, but redo all later stages.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The Delete processing outputs confirmation has a stage picker; its text says what is kept and what is deleted
- [x] #2 Stages offered: Everything, From cleanup (keep transcripts), Category, name and metadata
- [x] #3 After deleting, logs wait for Process pending
<!-- AC:END -->
