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
  - "Sources/TeamsRecorderCore/AudioEnvelope.swift"
  - "Sources/TeamsRecorderCore/AudioEchoDetector.swift"
  - "Sources/TeamsRecorder/Transcription/EchoEnvelopeReader.swift"
---

# Recording and audio

- Teams' mute state is only readable as text: find the button by AXDOMIdentifier `microphone-button` and read its label through the per-language table `TeamsMuteLabels`. Teams keeps the microphone open while muted (its per-process input keeps running), and the third-party local API is unavailable in managed Teams.
- The microphone records the speakers. Any recording or transcript change must account for echo: voice processing on the microphone engine (setting "Echo-onderdrukking", falls back to no voice processing per device) and `EchoFilter` when the tracks are merged.
- Never read or quote the user's meeting content when debugging. Measure with scripts that print counts only.
- Text matching misses most echo: the transcriber hears the echo differently. After the merge, before saving, `AudioEchoDetector` compares the audio (new transcriptions and re-transcriptions alike). Both tracks become an envelope: 8 kHz mono, 10 ms frames, log(1 + RMS) per frame (`EchoEnvelopeReader` streams the AAC in chunks, off the main thread). For each of your lines of at least 0.5 s (first 30 s at most), the Pearson correlation with the Teams envelope shifted 0 to 2.0 s earlier (step 20 ms) is computed; the highest counts. Your line is dropped when the correlation is at least 0.7, or at least 0.3 and at least 50% of its words (longer than 2 characters, lowercased) appear in one line of the others starting within 15 s; `EchoFilter` still applies too. A flat envelope in the window (muted, silence) skips the check. Measured on two meetings, one over the speakers and one with a headset: own speech almost always below 0.3, echo mostly 0.7 or more, and on a machine with Bluetooth latency echo often 0.3 to 0.7 with matching text. No Teams track: no check. Unreadable audio: the text-only result stays and the error goes to the error log. The log shows only the count ("Echo removed: N segments"). An hour of audio reads in about 2 s.
