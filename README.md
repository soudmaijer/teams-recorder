# Teams Recorder

A native macOS menu bar app that records every Microsoft Teams call automatically, so you never forget to record or transcribe a meeting. Recordings stay on your Mac. Transcripts and summaries are made on demand, locally or with a remote provider of your choice.

![Meeting overview with participants, transcript and summary](docs/screenshots/meetings.png)

## Features

- **Automatic recording.** The app detects when the Teams desktop app uses the microphone and starts recording. It stops 10 seconds after the call ends.
- **Two audio tracks per call.** `teams.m4a` holds the other participants (only the audio of Teams, no other system sound). `microphone.m4a` holds your own voice. Transcripts use this split to label who said what.
- **Meeting details.** For a scheduled meeting the subject, organizer and invitees come from your calendar. A call without a matching calendar event (for example "Meet now") is marked as ad hoc, and its title comes from the Teams meeting window.
- **Meeting overview.** All meetings grouped per day, searchable by subject and participant, with a player for the other participants, yourself, or both together.
- **Transcription.** Local with [whisper.cpp](https://github.com/ggerganov/whisper.cpp), or remote through any OpenAI-compatible `/audio/transcriptions` endpoint (OpenRouter, OpenAI). Language is detected automatically or chosen per meeting (Dutch, English).
- **Summaries.** Summary, decisions, action items and open questions, made by a local model (Ollama, LM Studio) or a remote one (OpenRouter, OpenAI). The instructions to the model are editable.
- **Model choice per meeting.** Settings holds the models you want to use and the defaults. Per meeting you pick one of them.
- **Launch at login.**
- **Automatic updates.** The app installs new releases itself (on by default).

## Requirements

- macOS 15 or later, Apple Silicon or Intel.
- Microsoft Teams desktop app (the new Teams, `com.microsoft.teams2`).
- For transcription: [Homebrew](https://brew.sh) with `ffmpeg`, and `whisper-cpp` for local transcription:

  ```bash
  brew install ffmpeg whisper-cpp
  ```

## Install

1. Download `TeamsRecorder-<version>.dmg` from the [latest release](https://github.com/soudmaijer/teams-recorder/releases/latest). It runs on Apple Silicon and Intel.
2. Open the DMG and drag **Teams Recorder** to **Applications**.
3. Start the app. The app is not notarized by Apple, so macOS blocks it the first time. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about Teams Recorder.

## Updates

The app checks for a new release at start and every 6 hours. It downloads the update, checks that it is signed with the same certificate as the installed app, and restarts. During a call it waits until the call has ended. Turn it off, or check by hand, in **Instellingen → Algemeen → Automatisch bijwerken**.

The app updates itself only when it is in `/Applications` or `~/Applications`. Version 0.1.0 has no updater: install 0.1.1 or later by hand once.

## Permissions

The app asks for these permissions on first use:

| Permission | Why |
|---|---|
| Microphone | Records your own voice. |
| Audio capture | Records the audio of Teams (the other participants). Asked when the first call starts. |
| Calendars | Finds the subject and invitees of a meeting. Your work account must be added in System Settings → Internet Accounts. |
| Accessibility | Reads the title of the Teams meeting window for ad hoc calls. |

## Usage

- The menu bar icon shows a waveform while waiting, and a record symbol during a call.
- **Opnames tonen** opens the meeting overview. **Instellingen** (in the menu, or bottom left in the overview) configures models, endpoints, API keys, launch at login and updates.
- In a meeting, pick a model and click **Transcriberen**, then **Samenvatten**.

<img src="docs/screenshots/settings.png" alt="Settings: launch at login, transcription models and remote provider" width="420">

Each meeting is stored in its own folder under `~/Library/Application Support/TeamsRecorder/Recordings/`:

| File | Content |
|---|---|
| `meta.json` | Start and end time, subject, organizer, invitees, ad hoc flag. |
| `teams.m4a`, `microphone.m4a` | Audio of the other participants and of you. |
| `transcript.json`, `transcript.md` | Transcript with timestamps and speakers. |
| `summary.json`, `summary.md` | Summary. |

Local whisper models are downloaded from Settings into `~/Library/Application Support/TeamsRecorder/Models/`. API keys are stored in the macOS Keychain.

## Recording consent

Recording a conversation can require the consent of everyone in it. In the EU, inform the participants before you record. You are responsible for using this app lawfully.

## Build from source

Swift 6 is enough: the Xcode Command Line Tools work, Xcode is not required.

```bash
swift test                                # unit tests
./scripts/create-signing-certificate.sh   # once: local signing certificate
./scripts/build-app.sh                    # build/Teams Recorder.app for this Mac
open "build/Teams Recorder.app"
```

The local signing certificate keeps the app's permissions across rebuilds. Without it the app is signed ad hoc, and macOS asks for every permission again after each build.

To build a universal DMG (Apple Silicon and Intel) for a release:

```bash
./scripts/make-dmg.sh 0.1.0   # build/TeamsRecorder-0.1.0.dmg
```

The screenshots in this README show made-up demo data. Regenerate them with:

```bash
"$(swift build --show-bin-path)/TeamsRecorder" --screenshots docs/screenshots
```

## Logs

```bash
/usr/bin/log stream --level info --predicate 'subsystem == "nl.sourcelabs.teamsrecorder"'
```

## How it works

| Part | Technology |
|---|---|
| Call detection | Core Audio process list: a Teams process with running input means a call. |
| Teams audio | Core Audio process tap (macOS 14.2+) on the Teams processes, through a private aggregate device. |
| Microphone | `AVAudioEngine`. |
| Calendar | EventKit. A meeting matches when it runs at the start of the call and has a Teams link or invitees. |
| Meeting title for ad hoc calls | Accessibility API on the Teams windows. |
| Transcription | `ffmpeg` and `whisper-cli`, or an OpenAI-compatible transcription API in 5-minute chunks. |
| Summary | OpenAI-compatible chat completions API. |
| Updates | GitHub Releases API, signature check with the Security framework. |
