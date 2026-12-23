<h1><img src="docs/icon.png" width="64" height="64" alt="" align="absmiddle"> Teams Recorder</h1>

A native macOS menu bar app that records every Microsoft Teams call automatically, so you never forget to record or transcribe a meeting. Recordings stay on your Mac. Transcripts and summaries are made on demand, locally or with a remote provider of your choice.

![Meeting details: recording and participants](docs/screenshots/meetings.png)

| Transcript | Summary |
|---|---|
| ![Transcript with speaker names](docs/screenshots/transcript.png) | ![Summary with topics, decisions and action items](docs/screenshots/summary.png) |

## Features

- **Automatic recording.** The app detects when the Teams desktop app uses the microphone and starts recording. It stops 10 seconds after the call ends. The menu bar icon turns red while it records.

  <img src="docs/screenshots/menu.png" alt="Menu bar menu during a recording" width="420">

- **Two audio tracks per call.** `teams.aac` holds the other participants (only the audio of Teams, no other system sound). `microphone.aac` holds your own voice. Transcripts use this split to label who said what. Recordings from before version 0.1.34 keep their `.m4a` files.
- **Follows your microphone.** The recording uses the microphone Teams records from, also when you switch between a headset and the built-in microphone during a call. The old microphone keeps recording until the new one delivers audio, so a switch leaves no gap. In Settings you can pick a fixed microphone instead.
- **Echo cancellation.** When you play Teams over your speakers, the microphone picks up the others too. Apple's voice processing takes the speaker sound out of the microphone (Settings › General › Echo cancellation, on by default; other audio is not turned down). If a microphone cannot run with it, that microphone records without it. When the transcript is made, your lines that repeat a line of the others within 8 seconds are left out; short replies like "ja" always stay. The app also compares the loudness of the microphone with the Teams audio up to 2 seconds earlier: a line that follows the Teams audio closely, or somewhat while its words match a line of the others, is echo and left out. The stored audio does not change.
- **Automatic transcript and summary.** Settings › General › After recording: turn on automatic transcription, and then automatic summary. When a recording is saved, it is transcribed with the default transcription model. When that transcript is saved, it is summarized with the default summary model, in the language of the meeting. With a provider model, the transcript text goes to that provider. Both settings are off by default.
- **Crash-safe audio.** The tracks are written in a format that stays playable up to the moment of a crash.
- **Silence trimmed.** After the call, silence at the start and end is cut from both tracks by the same amount, so they stay in step.
- **Meeting details.** For a scheduled meeting the subject, organizer and invitees come from your calendar. A call without a matching calendar event (for example "Meet now") is marked as ad hoc, and its title comes from the Teams meeting window.
- **Meeting overview.** All meetings grouped per day, searchable by subject and participant, with a player for the other participants, yourself, or both together.
- **Transcription.** Local with NVIDIA Parakeet v3 (on the Neural Engine, through [FluidAudio](https://github.com/FluidInference/FluidAudio)) or [whisper.cpp](https://github.com/ggerganov/whisper.cpp), or remote through any OpenAI-compatible `/audio/transcriptions` endpoint (OpenRouter, OpenAI). Language is detected automatically or chosen per meeting (Dutch, English). With both Parakeet and a whisper model downloaded, the default model is **Automatisch**: Parakeet for English, whisper (the best downloaded model, normally large-v3-turbo) for other languages, because Parakeet is weaker in Dutch. With language Dutch or English the engine follows directly. With language Automatisch, whisper first detects the language of each track on its 30 seconds with the most speech (`whisper-cli -dl`); English with a probability of at least 0.7 goes to Parakeet, another language to whisper in that language, and an unsure or failed detection to whisper with language detection. The line under the transcript shows per track which language and model were used.
- **Summaries.** Summary, decisions, action items and open questions, made by a local model or a remote one (OpenRouter, OpenAI). The app downloads local models and runs them itself with llama.cpp, or uses your own server (Ollama, LM Studio, or a llama-server you run yourself through "Andere"). The instructions to the model are editable.
- **Recommendations for your Mac.** Settings marks the local models that suit the chip and memory of this Mac. Parakeet on Apple Silicon, whisper on Intel. Local summary models need Apple Silicon and at least 24 GB of memory; with less, use a remote model.
- **Providers in one place.** OpenRouter, OpenAI, Ollama, LM Studio or any OpenAI-compatible server, each with its own URL and API key, used for both transcription and summaries.
- **Model choice per meeting.** Settings holds the models you want to use and the defaults. Per meeting you pick one of them.
- **Microsoft Graph sign-in (preparation).** The tab Outlook / Teams signs in to Microsoft Graph on your behalf and tests access to your profile and today's calendar. Recordings do not use it yet.
- **Launch at login.**
- **Automatic updates.** The app installs new releases itself (on by default).

## Requirements

- macOS 15 or later, Apple Silicon or Intel.
- Microsoft Teams desktop app (the new Teams, `com.microsoft.teams2`).
- Parakeet needs nothing else. For whisper and remote transcription, [Homebrew](https://brew.sh) with `ffmpeg` and `whisper-cpp`. For local summaries, `llama.cpp`:

  ```bash
  brew install ffmpeg whisper-cpp llama.cpp
  ```

  The experimental Qwen4 35B-A3B and LuceQwen4 35B Fast models need llama.cpp 1.1.1 or newer (`brew upgrade llama.cpp`) and a Mac with 48 GB of memory.

## Install

Run this in Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/soudmaijer/teams-recorder/main/install.sh | bash
```

Or with Homebrew:

```bash
brew trust soudmaijer/tap
brew install --cask soudmaijer/tap/teams-recorder
```

Both download the latest release and put **Teams Recorder** in **Applications** (the script also starts it). It runs on Apple Silicon and Intel. The app is not notarized by Apple; installed this way it opens without the "not opened" dialog that macOS shows for apps downloaded in a browser.

To install by hand instead: download `TeamsRecorder-<version>.dmg` from the [latest release](https://github.com/soudmaijer/teams-recorder/releases/latest), open it and drag **Teams Recorder** to **Applications**. macOS then blocks the app the first time: open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about Teams Recorder.

## Updates

The app checks for a new release at start and every 6 hours. It downloads the update, checks that it is signed with the same certificate as the installed app, and restarts. During a call it waits until the call has ended. Turn it off, or check by hand, in **Instellingen → Algemeen → Automatisch bijwerken**.

The app updates itself only when it is in `/Applications` or `~/Applications`. Version 0.1.0 has no updater: install 0.1.1 or later by hand once.

## Permissions

The app asks for these permissions:

| Permission | Why |
|---|---|
| Microphone | Records your own voice. |
| Audio capture | Records the audio of Teams (the other participants). Asked when the first call starts. |
| Calendars | Finds the subject and invitees of a meeting. Your work account must be added in System Settings → Internet Accounts. |
| Accessibility | Reads the title of the Teams meeting window for ad hoc calls. Optional: grant it in Settings → Algemeen. macOS forgets it after an update of a self-signed app; the button there clears the old entry and asks again. |
| Notifications | Tells you when a recording starts and is saved, and about updates. |

## Usage

- The app follows the macOS language (Dutch or English). Choose another one in **Instellingen → Algemeen → Taal**; it applies after a restart. The labels below are the Dutch ones.
- The menu bar icon shows a waveform while waiting, and a record symbol during a call.
- During a call the menu has **Opname stoppen** (keep what was recorded so far) and **Opname stoppen en verwijderen** (move it to the Trash). The next call is recorded again.
- **Opnames tonen** opens the meeting overview. **Instellingen** (in the menu, or bottom left in the overview) has five tabs: Algemeen (launch at login, Accessibility, updates), Transcriptie and Samenvatting (local models and which provider models to use), and Providers (the OpenAI-compatible servers with their URL and API key, shared by transcription and summaries), and Outlook / Teams (Microsoft Graph sign-in, see below).
- In a meeting, pick a model and click **Transcriberen**, then **Samenvatten**.
- The transcript shows your name instead of "Ik" (the macOS account name, or **Jouw naam** in Instellingen → Algemeen). "Anderen" gets the other person's name when there is exactly one: the only other invitee, or the title of an ad-hoc call. Type another name above the transcript and press Return.
- When several people speak through Teams, the app tells them apart on this Mac (FluidAudio, pyannote models) and calls them Speaker 1, Speaker 2; someone who joins halfway gets their own number. Name them above the transcript. Turn it off in Instellingen → Transcriptie → Sprekers.
- Once a meeting has a transcript, **Audio verwijderen** in its Opname section moves the audio to the Trash to free space. The transcript and summary stay; transcribing again is no longer possible.

<img src="docs/screenshots/settings.png" alt="Settings: transcription models with a recommendation for this Mac, and the remote provider" width="420">

Each meeting is stored in its own folder under `~/Library/Application Support/TeamsRecorder/Recordings/`:

| File | Content |
|---|---|
| `meta.json` | Start and end time, subject, organizer, invitees, ad hoc flag. |
| `teams.aac`, `microphone.aac` | Audio of the other participants and of you (`.m4a` in recordings from before 0.1.34). |
| `transcript.json`, `transcript.md` | Transcript with timestamps and speakers. |
| `summary.json`, `summary.md` | Summary. |

Local whisper and summary models are downloaded from Settings into `~/Library/Application Support/TeamsRecorder/Models/`, Parakeet into `~/Library/Application Support/FluidAudio/Models/`. A local summary model runs only while it is used: the app stops llama-server after 5 minutes without use. API keys are stored in the macOS Keychain (service `nl.sourcelabs.teamsrecorder.keys`) through a small helper inside the app, `Contents/Helpers/TeamsRecorderKeychain`. The helper stays the same in every version, so macOS asks once per key and not after each update; it only answers to Teams Recorder.

Long meetings: the model gets a compact transcript (one timestamp per speaker block, no markup). A built-in model runs with a 32k context; when the transcript does not fit, it gets 64k or 128k if this Mac has the memory (24 GB or 32 GB and up, with a q8_0 cache). When that is not enough, or a provider refuses the length, the transcript is summarized in parts and the notes are combined into one summary.

## Microsoft Graph (Outlook / Teams)

The tab **Outlook / Teams** prepares access to Microsoft Graph, so the app can later read richer meeting details than the macOS calendar gives. Usually no app registration is needed. The tab has three choices:

- **App**: **Graph Command Line Tools** (default, client ID `14d82eec-204b-4c2f-b7e8-296a70dab67e`). It is a Microsoft first-party public client: you consent once to `User.Read` and `Calendars.Read` (`offline_access` is requested with them), if your organization allows user consent. **Eigen app-registratie** takes the client ID of your own Entra app registration: a public client with the delegated permissions `User.Read` and `Calendars.Read`, redirect URI `msauth.nl.sourcelabs.teamsrecorder://auth` under **Mobile and desktop applications**, and **Allow public client flows** on. Microsoft Teams' own client ID is not offered: it gets no Graph token (`AADSTS65002`).
- **Tenant**: **Automatisch via account** (default, `organizations`: the home tenant of the account you sign in with), **Gevonden in Office** (the tenant ID in `~/Library/Preferences/com.microsoft.office.plist` or `com.microsoft.shared.plist`, shown in the tab; it can belong to another organization than your account), or **Eigen tenant-ID** (a GUID or a domain).
- **Methode**: **Browser** (default) opens the default browser with the authorization code flow and PKCE, redirected to `http://localhost:<free port>`; a one-shot listener on the loopback interface catches the code, shows "Klaar, je kunt dit tabblad sluiten" and gives up after 5 minutes. On a managed Mac the browser (Safari with the Microsoft Enterprise SSO extension) passes the device state, which Conditional Access may require (`AADSTS53003`). **Venster in de app** uses `ASWebAuthenticationSession` with the msauth redirect, so it works only with an own app registration. **Device code** shows a code to type at Microsoft's device login page, on any device, and polls until you have signed in; it cannot pass the device state.

**Testen** shows the chosen combination, the granted permissions, your name and mail (`/me`) and today's events (`/me/calendarView`). Errors show Microsoft's exact message and, for known codes (such as `AADSTS53003`, `65001`, `65002`, `50020`, `90072`, `70020`), what to do.

The refresh token is stored in the Keychain (service `nl.sourcelabs.teamsrecorder.keys`, account `graph-refresh-token`), together with the client ID and tenant that issued it in the app's preferences; a refresh always uses those. Changing the app or tenant signs you out. The access token stays in memory. **Afmelden** removes the refresh token. The choices are stored in the app's preferences.

<img src="docs/screenshots/outlook-teams.png" alt="Settings: Outlook / Teams tab with app, tenant and sign-in method" width="420">

## Recording consent

Recording a conversation can require the consent of everyone in it. In the EU, inform the participants before you record. You are responsible for using this app lawfully.

## Build from source

Swift 6 is enough: the Xcode Command Line Tools work, Xcode is not required.

```bash
./scripts/test.sh                         # unit tests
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
swift build && cp -R Resources/Localization/*.lproj "$(swift build --show-bin-path)/" && "$(swift build --show-bin-path)/TeamsRecorder" --screenshots docs/screenshots -AppleLanguages '(en)'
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
| Transcription | Parakeet TDT v3 with FluidAudio (Core ML), `ffmpeg` and `whisper-cli`, or an OpenAI-compatible transcription API in 5-minute chunks. |
| Summary | OpenAI-compatible chat completions API: llama-server started by the app, your own server, or a remote provider. |
| Microsoft Graph | OAuth 2.0 authorization code with PKCE (default browser with a Network.framework loopback listener, or `ASWebAuthenticationSession`) and the device code flow against the Microsoft identity platform v2.0, Keychain. |
| Updates | GitHub Releases API, signature check with the Security framework. |
