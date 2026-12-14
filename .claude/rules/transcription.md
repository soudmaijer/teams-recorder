---
paths:
  - "Sources/TeamsRecorderCore/WhisperArguments.swift"
  - "Sources/TeamsRecorderCore/AutomaticEngine.swift"
  - "Sources/TeamsRecorder/Transcription/**"
  - "Sources/TeamsRecorder/Summary/**"
---

# Transcription and summary

- whisper always runs with `-mc 0` (no previous-text context). Measured on a 30-minute call: without it, 3459 near-duplicate lines; with it and VAD, 1.
- Never use whisper's own `--vad` for times: it glues speech together and a line spanning several pieces starts at the first piece (a sentence said at 12:24 showed "0:31"; known whisper.cpp issues #4046, #4211). Instead `whisper-vad-speech-segments` (Silero) finds the speech, `SpeechBlocks` joins it into blocks (gap under 2 s, 0.2 s padding), and one `whisper-cli` run with a `-f` per block transcribes them; each block's segments are shifted by its start. Measured on a 58-minute call: 29 impossible lines → 0, words -0.3%, 20% slower, more short lines (mumbles, "yes").
- Fallback when the speech tool or VAD model is missing or fails: the whole file with `--vad`, and without VAD if that fails too.
- The whole file goes to whisper in one run. Do not chunk.
- Secrets (API keys, the Outlook refresh token) live in the login Keychain. Do not move them to files. macOS asks for the Keychain password once after each update (self-signed app); that is accepted.
- The summary dialog's language choice: Automatisch (zelfde als transcript, the default), Systeem (app language), Nederlands, Engels. Automatisch uses the language most tracks were detected in (a tie goes to the others' track) and falls back to the app language. `SummaryLanguage.instructions` switches unedited default instructions to that language and names it in the prompt.
- Recordings are raw AAC (ADTS) with no length in the file. Never use AVAudioPlayer or AVPlayer durations or seeking on them: their bit-rate estimate was off by up to 3x (1762 s and 5161 s for a 3046 s call). Use `AVAudioFile.length` and frame-exact scheduling (`AudioPlayer` runs on AVAudioEngine).
- Every summary and notes prompt ends with `SummaryLanguage.onlyWhatWasSaid` (nothing invented, unclear means left out), also after instructions the user edited. Long meetings summarized in parts write their notes in the summary language too, or topic titles mix languages.
- Focus: an optional field in the Samenvatten dialog (`SummaryFocus`), added to the instructions of the whole request, of every part and of the combine step, and stored in `Summary.focus` so Opnieuw fills it in again.
- Parts pass on people (`PartContext`): every part starts its notes with `### People` ("- Name: role"); the app reads that list back and gives the merged list to the next part. This only happens when a meeting is read in parts; a whole request needs it not.
- Review pass (`SummaryReview`): only after a summary made in parts (local or provider), one request with the combined summary, the people of the parts and the focus, not the transcript. It may only make names and roles consistent, remove contradictions and merge double topics. A result with under 80% of the words, an empty result or a failed request keeps the combined summary. Progress shows "Samenvatting controleren…".
- The dialog says a meeting will be read in parts only when the chosen built-in model will do so (`SummaryService.readsInParts`), and that a provider reads it at once but then receives the transcript.
- `summary.json` stores the language the summary was written in; the summary line shows it as a pill next to the model. Older summaries have none and show no language pill.
- Whisper cuts sentences over two segments. `Transcript.readableSegments` joins them for display and copy (same speaker, gap under 1.5 s, no `.?!…` at the end, at most 400 characters). The stored transcript stays as the engine made it.
- Every speaker has its own color: you in the accent color, others from `SpeakerColor` by speaker number (`SpeakerPalette.index`).
- Whisper can start a segment at a short noise long before the words (20 words "from 0:31 to 12:35"). `SegmentTiming.corrected` moves a start back to end − words / 2.5 s when the segment lasts longer than 3 × that + 5 s, then sorts again. Part of `readableSegments`, so stored transcripts improve too.
- Without a headset the microphone records the others too. `EchoFilter` (part of `readableSegments`) leaves out your line when it has at least 3 words, lies within 2 s of a line of the others, and at least 75% of its words appear in one piece in that line. Measured on local calls: only the 4 real echoes at the start of one call, no false hits ("Ja, dat is akkoord." with the words spread over a long line stays).
- With several recognized other speakers, a line of the others without a number shows "Onbekend" in gray. Speaker recognition skips short bits ("Ja.", "Nee."); the app does not guess who said them (user decision).
- Local chat models can be split GGUFs (`LocalChatModel.repositoryFiles`): several files go to `Models/<id>/`, llama-server opens the first. A single file stays at the top of `Models/`.
- `readsLongMeetingsWhole` models (Qwen4 35B-A3B, LuceQwen4 35B Fast) skip the half-hour parts and read a long meeting in one request up to the largest context. Measured on a synthetic 82k-token training (M4 Pro, 48 GB, llama.cpp 1.1.1, q8_0 cache, thinking off): Qwen4 168 s, 451 words, feedback of 5/5 students correct, 21 GB RSS; Gemma 4 12B in one request 664 s, 237 words, 4/5. Needs llama.cpp 1.1.1 or newer. `isExperimental` models are offered but never recommended until measured on real meetings. LuceQwen4 35B Fast (Lucebox fine-tune of the same base, UD-Q4_K_XL) is not measured here; its gain is shorter thinking, and the app runs with thinking off.
- whisper-cli runs with `-np`, which hides the per-file `main: processing` line. Short blocks report only 100%, so the next progress line after 100% (or a drop in percentage) starts the next block. Test progress parsing with the exact arguments the app passes.
- After a Homebrew update a tool can fail to load (dyld). Verify with a short trial run before blaming the app.
