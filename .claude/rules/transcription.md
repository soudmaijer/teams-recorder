---
paths:
  - "Sources/TeamsRecorderCore/WhisperArguments.swift"
  - "Sources/TeamsRecorderCore/AutomaticEngine.swift"
  - "Sources/TeamsRecorder/Transcription/**"
  - "Sources/TeamsRecorder/Summary/**"
---

# Transcription and summary

- whisper always runs with `-mc 0` (no previous-text context) and Silero VAD (`--vad -vm ggml-silero-v5.1.2.bin`). Measured on a 30-minute call: the default gave 3459 near-duplicate lines, this gave 1, and it ran twice as fast. If VAD fails, retry once without VAD.
- The whole file goes to whisper in one run. Do not chunk.
- Secrets (API keys, the Outlook refresh token) live in the login Keychain. Do not move them to files. macOS asks for the Keychain password once after each update (self-signed app); that is accepted.
