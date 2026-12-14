---
paths:
  - "Sources/TeamsRecorder/MicrophoneRecorder.swift"
  - "Sources/TeamsRecorder/TeamsAudioTapRecorder.swift"
  - "Sources/TeamsRecorder/TeamsMuteWatcher.swift"
  - "Sources/TeamsRecorder/RecordingController.swift"
  - "Sources/TeamsRecorder/ContinuousAudioFile.swift"
  - "Sources/TeamsRecorderCore/TeamsMuteLabels.swift"
  - "Sources/TeamsRecorderCore/MuteSilencer.swift"
  - "Sources/TeamsRecorderCore/EchoFilter.swift"
  - "Sources/TeamsRecorderCore/Transcript.swift"
---

# Recording and audio

- Teams' mute state is only readable as text: find the button by AXDOMIdentifier `microphone-button` and read its label through the per-language table `TeamsMuteLabels`. Teams keeps the microphone open while muted (its per-process input keeps running), and the third-party local API is unavailable in managed Teams.
- The microphone records the speakers. Any recording or transcript change must account for echo: voice processing on the microphone engine (setting "Echo-onderdrukking", falls back to no voice processing per device) and `EchoFilter` when the tracks are merged.
- Never read or quote the user's meeting content when debugging. Measure with scripts that print counts only.
