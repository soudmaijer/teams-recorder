---
paths:
  - "Sources/**/*.swift"
---

# Performance and shared code

## View bodies

- A view body never reads or decodes a file. Transcripts and summaries come from the service caches (`RecordingCache` in `TranscriptionService` and `SummaryService`). Derived data, such as `readableSegments` and speaker names, is cached or computed once per body and passed on.
- An existence check uses the cache or `fileExists`, never a decode.
- Every save, refresh or delete of a transcript or summary drops the cache entry and bumps `revision`. Deleting a recording calls `forget(_:)`, because a folder name can be reused.
- Formatters (`DateFormatter` and similar) are created once, not per row.

## Published state

- A `@Published` property fires `objectWillChange` even when the value is unchanged. On a timer path, assign only when the value changes.
- Progress callbacks re-render every view that observes the service. Keep heavy work out of those views; see View bodies.

## The recordings list

- `store.list()` scans and decodes every `metadata.json`. It runs only at launch, when the window appears and on the refresh button.
- After a change, the controller updates the one recording in memory (`RecordingList.upserting` and `removing`, via `updateList(with:)` and `removeFromList(_:)`). Remove from the list only after the store delete succeeded.
- To find one recording, use `RecordingStore.recording(withID:)`, not `list()`.

## Main thread

- Core Audio property reads and Accessibility tree walks run off the main actor. The 2 s poll reads on a detached task (`TeamsReading`), then handles the result on the main actor. `PollGate` skips a tick while the previous read still runs, so readings stay in order.
- The window and tile reads in the poll run only when a recording waits for its meeting or title.
- Audio devices are opened and closed in `CallAudio`, on its own queue: that takes seconds. Only quitting waits for it.
- Exception on the main actor: `recordCurrentCall` (one read after a click).
- `TeamsRecorder --check-responsiveness` (release build) measures how long the main thread is stuck per action in the meetings window.

## Shared code

- Job state for transcription and summary is `JobStatus<Progress>`, with `isRunning` and `progress`. A section shows progress through `JobStatus.progressView`, not a copy of the switch.
- Services forward settings and model changes with `forwardChanges(of:and:)`.
- Before adding a helper, search both services and both sections for the same logic. Duplicated logic between transcription and summary goes into one shared type.

## Quadratic work

- A pairwise comparison over transcript lines (as in `EchoFilter`) filters on the time window first and tokenizes each line at most once.
