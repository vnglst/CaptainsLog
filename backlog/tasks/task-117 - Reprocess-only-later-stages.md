---
id: TASK-117
title: Reprocess only later stages
status: Verify
assignee: []
created_date: '2026-11-27T17:00:15Z'
updated_date: '2026-11-27T17:58:29Z'
labels: []
dependencies: []
ordinal: 105000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
It should be possible to reprocess just one of the later processing stages (i.e. only re-categorize a log).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The log's … menu has a Reprocess submenu
- [x] #2 Reprocess offers: Everything (from audio), From cleanup (keep transcript), Category, name and metadata
- [x] #3 Applies to one log at a time
- [x] #4 Previous results of the reprocessed steps are cleaned up, to avoid cluttering with outdated files
<!-- AC:END -->
