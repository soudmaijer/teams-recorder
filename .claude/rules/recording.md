---
paths:
  - "Sources/TeamsRecorder/CallAudio.swift"
  - "Sources/TeamsRecorder/ChannelRecovery.swift"
  - "Sources/TeamsRecorder/CoreAudioHelpers.swift"
  - "Sources/TeamsRecorder/DeviceWatcher.swift"
  - "Sources/TeamsRecorder/MicrophoneEngine.swift"
  - "Sources/TeamsRecorder/MicrophoneRecorder.swift"
  - "Sources/TeamsRecorder/TeamsAudioProcesses.swift"
  - "Sources/TeamsRecorderCore/EngineSwitcher.swift"
  - "Sources/TeamsRecorderCore/SourceHandover.swift"
  - "Sources/TeamsRecorderCore/MicrophoneSelection.swift"
  - "Sources/TeamsRecorder/TeamsAudioTapRecorder.swift"
  - "Sources/TeamsRecorder/TeamsMuteWatcher.swift"
  - "Sources/TeamsRecorder/RecordingController.swift"
  - "Sources/TeamsRecorder/ContinuousAudioFile.swift"
  - "Sources/TeamsRecorderCore/TeamsMuteLabels.swift"
  - "Sources/TeamsRecorderCore/MuteSilencer.swift"
  - "Sources/TeamsRecorderCore/EchoFilter.swift"
  - "Sources/TeamsRecorderCore/Transcript.swift"
  - "Sources/TeamsRecorderCore/AudioEnvelope.swift"
  - "Sources/TeamsRecorderCore/AudioEchoDetector.swift"
  - "Sources/TeamsRecorder/Transcription/EchoEnvelopeReader.swift"
---

# Recording and audio

Each part has one job. Put a change in the part that has that job, not where the symptom shows.

| Part | Job |
|---|---|
| `CallAudio` | The only entry point: starts and stops both tracks in order, off the main thread, with one start time |
| `MicrophoneRecorder` | Decides when another microphone engine is needed |
| `EngineSwitcher` (Core) | Makes, replaces and stops engines, and starts without echo cancellation when it fails, or stays silent, with it. First start and restart are the same route |
| `MicrophoneEngine` | One engine on one device: everything macOS wants for the format, the tap and voice processing |
| `TeamsAudioTapRecorder` | The Teams track |
| `ChannelRecovery` | When to try again, and when to give up, for both tracks |
| `ContinuousAudioFile` | One file format and one timeline: converts, and fills missed time with silence, also at the start |
| `DeviceWatcher` | Registers and removes every Core Audio listener |
| `TeamsAudioProcesses`, `TeamsWindowReader.bundleID` | What counts as Teams |

- With voice processing the audio unit has two devices: element 0 is the speaker, element 1 the microphone. Setting the microphone on element 0 makes macOS stop the unit again and again (error -10875 in the log).
- A microphone can report 0, 1, 2 or more channels (9 with voice processing). `AVAudioFormat` returns nil for more than 2 channels without a layout.
- Keep stopped engines for a while: macOS can still deliver a notice to them, and releasing them at once crashes the app.

- Teams' mute state is only readable as text: find the button by AXDOMIdentifier `microphone-button` and read its label through the per-language table `TeamsMuteLabels`. Teams keeps the microphone open while muted (its per-process input keeps running), and the third-party local API is unavailable in managed Teams.
- The microphone records the speakers. Any recording or transcript change must account for echo: voice processing on the microphone engine (setting "Echo-onderdrukking", falls back to no voice processing per device) and `EchoFilter` when the tracks are merged.
- Never read or quote the user's meeting content when debugging. Measure with scripts that print counts only.
- Text matching misses most echo: the transcriber hears the echo differently. After the merge, before saving, `AudioEchoDetector` compares the audio (new transcriptions and re-transcriptions alike). Both tracks become an envelope: 8 kHz mono, 10 ms frames, log(1 + RMS) per frame (`EchoEnvelopeReader` streams the AAC in chunks, off the main thread). For each of your lines of at least 0.5 s (first 30 s at most), the Pearson correlation with the Teams envelope shifted 0 to 2.0 s earlier (step 20 ms) is computed; the highest counts. Your line is dropped when the correlation is at least 0.7, or at least 0.3 and at least 50% of its words (longer than 2 characters, lowercased) appear in one line of the others starting within 15 s; `EchoFilter` still applies too. A flat envelope in the window (muted, silence) skips the check. Measured on two meetings, one over the speakers and one with a headset: own speech almost always below 0.3, echo mostly 0.7 or more, and on a machine with Bluetooth latency echo often 0.3 to 0.7 with matching text. No Teams track: no check. Unreadable audio: the text-only result stays and the error goes to the error log. The log shows only the count ("Echo removed: N segments"). An hour of audio reads in about 2 s.
