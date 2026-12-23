# Changelog

What changed in each version. The newest version is at the top.

## 0.9.17 (2026-12-23)

- When the microphone delivers no audio with echo cancellation on, the app now records it without echo cancellation after about 4 seconds.
- When you switch to a microphone that delivers no audio, the app now notices and starts it again. The previous microphone keeps recording until then.

## 0.9.16 (2026-12-23)

- Fixed the cause of microphone restarts with echo cancellation on: the app also set the microphone as the speaker device. You could hear these restarts during a call.
- macOS no longer asks for your Keychain password after every update. After this update it asks one last time for each saved key: choose "Always Allow".
- The microphone and Teams tracks now share one start time, so they stay in step when a device starts late.
- When a track cannot be recorded anymore, the floating recorder shows it in red.

## 0.9.15 (2026-12-23)

- The menu bar shows the running job next to the icon, such as "Transcription 45%".
- Fixed the app not reacting for seconds when a recording starts or stops.
- Fixed the folded floating recorder: a click unfolds it again, and you can drag it from anywhere.

## 0.9.14 (2026-12-23)

- Fixed the microphone not being recorded with echo cancellation on. macOS then delivers more than 2 channels, and the app could not create a file for that.
- A microphone that does not start now shows a notification, and appears in red in the floating recorder.
- Teams audio that starts after the beginning of the call is now recorded too.
- Trimming silence no longer shortens the longer track when the other one stopped earlier.
- An update waits for running calls, transcriptions and summaries. Quitting during a call finishes the recording.
- After you unmute in Teams, about 0.1 second is lost instead of a whole second.
- Speaker names stay with the right person when you transcribe again.
- A summary the model cut off no longer replaces the previous one. An empty transcript is not summarized.
- A meeting title is saved without pressing Enter.
- Cancelled and declined events no longer count, and the name of a chat no longer becomes the meeting title.
- Ollama: when a transcript does not fit the context, the app summarizes it in parts.
- The floating recorder follows the light or dark theme and starts at the top right.
- install.sh waits until a running recording is done.

## 0.9.13 (2026-12-21)

- Fixed the floating recorder being invisible in 0.9.12.

## 0.9.12 (2026-12-21)

- Fixed a crash at the start of a recording, caused by the floating recorder resizing itself endlessly.

## 0.9.11 (2026-12-17)

- A small floating recorder shows while a call is recorded: the recording time, a stop button, and per channel the device and a level meter. It folds to a dot with two meters and remembers where you put it.

## 0.9.10 (2026-12-17)

- Fixed the microphone not being recorded since echo cancellation was added. When macOS reports no usable format with echo cancellation, the microphone now records without it.

## 0.9.9 (2026-12-15)

- Fixed a crash when the microphone could not start at the beginning of a recording.

## 0.9.8 (2026-12-15)

- The menu bar menu shows a "Running" section with the transcriptions and summaries that are running or queued, with their progress. Click one to open the recordings window.

## 0.9.7 (2026-12-14)

- New experimental summary model: LuceQwen4 35B Fast (needs 48 GB of memory).

## 0.9.6 (2026-12-14)

- Smoother app: the Teams call check runs off the main thread, the recording details read the transcript and summary once instead of on every redraw, and the recordings list no longer rescans the disk after each change.

## 0.9.5 (2026-12-14)

- The menu bar icon is the app logo. The dot turns red while recording.

## 0.9.4 (2026-12-14)

- Automatic transcript and summary after a recording (Settings › General › After recording). Both are off by default and use the default models.

## 0.9.3 (2026-12-14)

- Errors in recording, updates, the calendar, the connection test, launch at login, audio settings and model downloads now show a short, clear message with a fix, and go to the Foutlog.
- New messages for a full disk, missing folder access, an unexpected server answer and an expired Outlook sign-in. Microsoft's own error text is never shown or stored.
- Cancelling something yourself, and a failed background update check, no longer fill the Foutlog.

## 0.9.2 (2026-12-14)

- Lines of others that your microphone picked up from the speakers no longer appear under your name. After transcription the app compares your microphone with the Teams audio, and drops lines that follow the Teams sound. With a headset nothing changes. Transcribe an older meeting again to clean it up.

## 0.9.1 (2026-12-14)

- The transcription progress bar now really moves on per stretch of speech. In 0.8.9 and 0.9.0 it could still stop at 1% while transcription kept running.

## 0.9.0 (2026-12-14)

- Echo cancellation for the microphone: when Teams plays over the Mac speakers, the microphone no longer records it. Turn it off in Settings › General › Recording if your microphone sounds odd.
- The transcript drops your microphone lines that repeat what the others said, so echo no longer shows up as double sentences. Transcribe an older meeting again to clean it up.

## 0.8.9 (2026-12-14)

- The transcription progress bar moves on again for short stretches of speech. It used to stop at a few percent while transcription kept running.
- Errors in Transcript and Samenvatting show a short, clear message with a fix, for example "Run: brew upgrade whisper.cpp" after a Homebrew update. Details and a copy button show the technical text.
- New Settings tab Foutlog: the last 200 errors, with time, area, message and fix. It never stores meeting titles, names, transcript text, keys or server responses.

## 0.8.8 (2026-12-14)

- Mute detection finds the Teams mute button directly, which is faster and more reliable.
- Mute detection understands Teams in Dutch, English, German, French and Spanish. German, French and Spanish are not yet checked in a real call.
- When the app finds the mute button but does not recognise its language, the Microfoon row says the mute state is unknown and the microphone records as normal.

## 0.8.7 (2026-12-14)

- While you are muted in Teams, the microphone track records silence. The track keeps running, so both tracks stay aligned.
- The Microfoon row under "Opgenomen kanalen" shows when you are muted in Teams.
- When the app cannot tell whether you are muted, the microphone records as normal.

## 0.8.6 (2026-12-14)

- The app has its own icon: a white waveform with a red record dot on graphite. It shows in the Dock, Finder, the About window and the update dialog.

## 0.8.5 (2026-12-14)

- Providers: the API choice has a new option, Automatic. It decides by the base URL first (for example `/anthropic`), then by the model (`claude-…` means Anthropic), and otherwise uses OpenAI-compatible. New providers start on Automatic; a chosen API always wins.

## 0.8.4 (2026-12-14)

- Summary: headings are written in the language of the summary, also with Claude models.
- Summary: the instructions have separate rules: make nothing up, do not expand abbreviations or explain unknown terms, do not guess names.
- Settings: every text field (model ID, your name, client ID, tenant ID, speakers, find and replace) now looks like an input field.
- The changelog and release notes are in English.

## 0.8.3 (2026-12-14)

- The connection test for Anthropic gateways asks your summary model for one token, so gateways that check per model no longer report "key rejected". A rejected key shows the error code.
- A base URL with "anthropic" in it selects the Anthropic API automatically. A trailing slash, `/v1` or `/v1/messages` no longer matters.

## 0.8.2 (2026-12-14)

- Providers: the "Test connection" button checks the address and the API key.
- Providers: spaces and line breaks are removed from the base URL and the key; below the key you see which key it is and how long it is.
- Providers: support for the Anthropic Messages API, for Anthropic and for gateways that pass it through.
- Providers: the key can also be sent in a header of its own (for example `api-key`); "Sent with each request" shows which headers are sent.
- Summary: the instructions and all text sent to the model are in English; the summary is written in the language you choose.

## 0.8.1 (2026-12-14)

- The update window shows what is new since your version.
- After an update, Settings › General has a "What's new" button.
- New: CHANGELOG.md with all versions. The release notes on GitHub link to it.

## 0.8.0 (2026-12-14)

- Participants are listed under Required and Optional, with their reply to the invitation: accepted, tentative, declined or no response.
- The invitation description is shown with the meeting, without the Teams block. A recording keeps it, and the summary uses it as context.

## 0.7.1 (2026-12-14)

- Delete downloaded models you no longer use, in Settings. The default model and models in use for a transcript or summary are protected.
- You can also delete loose files in the model folder, such as an interrupted download.

## 0.7.0 (2026-12-14)

- New experimental local model: Qwen4 35B-A3B (Macs with 48 GB). It reads a long meeting in one go instead of in parts. On a synthetic 2 hour 45 minute training it was four times faster than Gemma 4 12B, and it found the feedback for all five students.
- Requires llama.cpp 1.1.1 or newer: `brew upgrade llama.cpp`.

## 0.6.0 (2026-12-13)

- Link to calendar: link a recording afterwards to an appointment from Outlook or your Mac's calendar. The recording gets the title and participants.
- Find and replace in a summary, for example for a misheard name.

## 0.5.2 (2026-12-12)

- A summary made in parts gets one more check: names and roles match, no contradictions or duplicate topics. A check that loses content is not used.

## 0.5.1 (2026-12-12)

- The focus field in Summarize is a text box of a few lines.
- After the Keychain prompt, the window comes to the front again.

## 0.5.0 (2026-12-12)

- Summarize has an optional Focus field, for example "feedback per student". Summarize again fills it in again.
- Long meetings read in parts pass names and roles on from part to part.
- The window says when the chosen model reads a meeting in parts.

## 0.4.10 (2026-12-12)

- Naming speakers keeps all names, even if one speaker is left empty.

## 0.4.9 (2026-12-12)

- A meeting is also recognized when Teams calls the window "Microsoft Teams-vergadering".
- In Summary, the explanation is above the Summarize button.

## 0.4.8 (2026-12-10)

- The transcript and summary box stops neatly above the player.
- The progress of Redo is at the top right, next to the buttons.

## 0.4.7 (2026-12-10)

- Short lines without a recognized speaker are called Unknown, in grey.
- The transcript and summary box grows with the window.

## 0.4.6 (2026-12-10)

- Without a headset, your microphone picks up the other people. The transcript now leaves out those duplicate lines.

## 0.4.5 (2026-12-10)

- A meeting that you are recording or have already recorded no longer also appears under Upcoming.

## 0.4.4 (2026-12-10)

- Local Whisper puts every line at the right time: the app finds the stretches of speech itself and transcribes them separately. A sentence no longer appears minutes too early because of mumbling before it.
- Existing transcripts get an estimated correction; click Redo for the exact times.

## 0.4.3 (2026-12-10)

- The Speakers button is next to Redo and Copy above the transcript.
- In Details, the recording is at the top.

## 0.4.2 (2026-12-10)

- Every speaker in the transcript has a color of their own.
- Sentences that Whisper split over two lines are back on one line.

## 0.4.1 (2026-12-10)

- The Redo button is now next to Copy, at the transcript and the summary.

## 0.4.0 (2026-12-10)

- Multiple Outlook accounts: add accounts in Settings › Outlook / Teams. Calendars are merged; your current sign-in stays.
- The summary shows the language it is written in.

## 0.3.18 (2026-12-10)

- Summary language choices (Automatic, System, Dutch, English); detected languages for every transcript; long summaries stay in one language; prompts forbid invented content; copy button and Settings row no longer overlap text.

## 0.3.17 (2026-12-10)

- Correct recording length and exact seeking in the player; solid backgrounds for the Settings bar and copy button.

## 0.3.16 (2026-12-10)

- Refresh button in the window toolbar reloads meetings and calendars.

## 0.3.15 (2026-12-10)

- Choose the summary language, defaulting to the transcript's language; theme choice is a dropdown.

## 0.3.14 (2026-12-10)

- Outlook account name and today's meetings appear right after sign-in; Graph throttling is handled; refresh button and folding for long meeting lists.

## 0.3.13 (2026-12-10)

- Shows when updates were last checked; Outlook stays signed in when the Keychain read fails at launch; clearer Organisation choice with an Automatic default.

## 0.3.12 (2026-12-10)

- Explains what to do when a meeting has no transcript or summary; Summarize is off while transcribing.

## 0.3.11 (2026-12-10)

- Today's upcoming meetings in the sidebar with a Join in Teams button; transcript source on one line with model and language pills.

## 0.3.10 (2026-12-10)

- The audio player no longer covers the buttons under the transcript.

## 0.3.9 (2026-12-10)

- Checking for updates in Settings shows the update dialog, above every window.

## 0.3.8 (2026-12-10)

- Outlook first, then the macOS calendar, both matched on the Teams title; whisper without repetition loops (-mc 0 and VAD); Outlook account shown; Microsoft Office first; short test result.

## 0.3.7 (2026-12-10)

- Link ad-hoc calls to Outlook meetings through Microsoft Graph; Office sign-in with the .default scope; show the signed-in account; the Teams window title is no longer taken as a person's name.

## 0.3.6 (2026-12-08)

- Permissions in Settings are now switches that follow the real status.

## 0.3.5 (2026-12-08)

- Setting to show the app in the Dock and Cmd-Tab (Settings → General → App).

## 0.3.4 (2026-12-08)

- Permissions section in Settings (Accessibility, notifications) with repair buttons, and a warning while recording an ad-hoc call without Accessibility.

## 0.3.3 (2026-12-08)

- Read call participants from the Teams window (ad-hoc calls), and fix the compact meeting-view title.

## 0.3.2 (2026-12-08)

- Signing in to Microsoft is more reliable: a strange local request no longer breaks it.
- The token is refreshed automatically; clearer error messages.
- Long transcriptions no longer lose text.
- Silences on your own track (***) are removed from the transcript.
- You can record a call that is already running again; no more empty recording after hanging up.

## 0.3.1 (2026-12-08)

- Outlook / Teams: Microsoft Office as a fallback app, with Device code. For organizations that block Graph Command Line Tools (error AADSTS50105).

## 0.3 (2026-12-08)

- Automatic model: Parakeet for English, Whisper for other languages, with language detection per track.
- Below the transcript, the language and model are shown per track.

## 0.2.3 (2026-12-08)

- Fix: long transcriptions with Whisper got stuck.
- The progress shows the percentage across both tracks.

## 0.2.2 (2026-12-08)

- Outlook / Teams shows which account you are signed in with.
- Azure CLI is no longer an option.
- All-day appointments show 'All day'.

## 0.2.1 (2026-12-08)

- Outlook / Teams: choose the app (Graph Command Line Tools, Azure CLI or your own), the tenant and the sign-in method (browser, window or device code).
- After a manual stop: 'Record this call anyway'.
- Stop buttons in the menu are in a block of their own.

## 0.2 (2026-12-08)

- The transcript shows the recognized speakers: Me, Speaker 1, Speaker 2 and so on.
- A renamed meeting no longer becomes a speaker name.
- New Outlook / Teams tab in Settings: sign in to Microsoft Graph and test.

## 0.1.47 (2026-12-08)

- The summary starts at the same height as the transcript.

## 0.1.46 (2026-12-08)

- The app now uses the Liquid Glass style of macOS.

## 0.1.45 (2026-12-08)

- You name speakers in a window of their own. 'Created on …' is below the title of Transcript and Summary.

## 0.1.44 (2026-12-08)

- Fix: old ad-hoc recordings no longer show 'Join meeting' as title and speaker name.

## 0.1.43 (2026-12-08)

- Fix: the Teams join screen is no longer used as title and speaker name.

## 0.1.42 (2026-12-08)

- Options for transcribing and summarizing in one window. Player bar: bigger, space plays and pauses. Stop recording from the window. Theme: System, Dark or Light.

## 0.1.41 (2026-12-08)

- Player bar at the bottom of every tab. Setting to merge speakers, also per meeting.

## 0.1.40 (2026-12-08)

- About window with a link to the issue board. Clearer explanation at the summary. Menu option 'Quit Teams Recorder'.

## 0.1.39 (2026-12-07)

- Silence at the start and end of a recording is cut off after the call.

## 0.1.38 (2026-12-07)

- Seamless switching of microphone: the old microphone keeps recording until the new one delivers audio.

## 0.1.37 (2026-12-07)

- The recording follows the microphone that Teams uses, even if you switch during a call.

## 0.1.36 (2026-12-07)

- Switching between headset and built-in microphone during a call works. Teams audio keeps the right length after a switch.

## 0.1.35 (2026-12-07)

- No more crash when the headset changes format while a call stops.

## 0.1.34 (2026-12-07)

- Recordings stay usable after a crash. No more crash when stopping a call with a Bluetooth headset.

## 0.1.33 (2026-12-07)

- Recording starts again with a Bluetooth headset in call mode. Audio is always saved at 48 kHz.

## 0.1.32 (2026-12-07)

- Settings are organized more logically: App, Recording and Updates; your name is under Speakers.

## 0.1.31 (2026-12-07)

- No more stuttering audio during a recording: the microphone kept restarting.

## 0.1.30 (2026-12-07)

- Check for updates in the menu shows a window: no update, or the question to install the update.

## 0.1.29 (2026-12-07)

- Opening via Spotlight or Finder shows the window with the recordings.

## 0.1.28 (2026-12-07)

- No more crash when you connect a Bluetooth headset during a recording.
- Teams audio through a Bluetooth headset has the right length (no longer 2 to 3 times too fast).

## 0.1.27 (2026-12-07)

- The app records the microphone that Teams uses, such as a Bluetooth headset.
- Choose a microphone yourself in Settings, or during a recording under Recorded channels.

## 0.1.26 (2026-12-07)

- A microphone that does not start (Bluetooth headset) is tried again.
- Participants of an ad-hoc call are listed before the transcript.

## 0.1.25 (2026-12-07)

- The recording continues if you switch to a headset during a call. If that fails, you get a notification.

## 0.1.24 (2026-12-07)

- The update check also works when the GitHub API limit is reached.

## 0.1.23 (2026-12-07)

- Teams audio no longer plays too fast after switching to a Bluetooth headset.
- During a recording you see the device and a level bar per channel.
- Toolbar like in Notes: tabs in the middle, search on the right.
- Delete a meeting with a right-click in the list.
- Check for updates from the menu.
- Summary and transcript have the same font size.

## 0.1.22 (2026-12-07)

- The microphone keeps recording if you switch devices during a conversation (headset, AirPods).

## 0.1.21 (2026-12-07)

- Meeting details, transcript and summary in tabs
- Fix: a long summary with a built-in model no longer fails with an empty answer (llama-server was stopped while it worked)

## 0.1.20 (2026-12-07)

- Participants: who was present (from the transcript, with speaking time) apart from who was invited

## 0.1.19 (2026-12-07)

- Fuller summaries: a 'Topics discussed' section with timestamps, length that follows the meeting
- Long meetings (45 min and up) read in half-hour parts by built-in models, for more detail
- Install with one curl command (see README)

## 0.1.18 (2026-12-07)

- Progress per phase while transcribing and summarizing, with elapsed time
- Copy a transcript or summary to the clipboard
- Your name instead of 'Ik', and the other person's name when there is one
- Other participants told apart (Speaker 1, 2, …) on this Mac, each can be named

## 0.1.17 (2026-12-07)

- Long meetings: compact transcript for the model, a larger context for built-in models when the Mac has the memory, and summarizing in parts as last resort
- Readable error messages instead of raw HTTP responses

## 0.1.16 (2026-12-06)

- Choose the app language in Settings → General (System, Nederlands, English), with a restart button

## 0.1.15 (2026-12-06)

- English user interface, following the macOS language (per app in System Settings)
- Titles above every Settings section
- Transcript and summary in a framed box
- Delete the audio of a transcribed meeting to free space (moves to the Trash, after confirmation)

## 0.1.14 (2026-12-06)

- Transcribe and summarize buttons beside the model picker
- 'Gemaakt …' caption below the transcript and summary

## 0.1.13 (2026-12-06)

- Spinner while an update downloads; install buttons disabled meanwhile
- 'Toon in Finder' on the same line as 'Gemaakt …'

## 0.1.12 (2026-12-06)

- 'Gemaakt op deze Mac met …' or 'Gemaakt via <provider> met …', with the model in a pill
- 'Toon in Finder' below the line

## 0.1.11 (2026-12-06)

- Stop the current recording from the menu, or stop and move it to the Trash
- The next call is recorded again

## 0.1.10 (2026-12-06)

- Scrollable summary
- 'Gemaakt met … op …' above transcript and summary, with a 'Toon in Finder' link
- Built-in local models shown separately from providers; provider menu split into Cloud and own server; llama-server preset removed

## 0.1.9 (2026-12-06)

- Providers tab: configure OpenRouter, OpenAI, Ollama, LM Studio or any OpenAI-compatible server once, with its URL and API key, and use it for both transcription and summaries. Existing settings and API keys are taken over.
- Accessibility is a switch, like the other settings.

## 0.1.8 (2026-12-06)

- Parakeet v3 transcription on the Neural Engine, recommended on Apple Silicon.
- Settings split into tabs: Algemeen, Transcriptie, Samenvatting.
- The Accessibility button clears the stale entry of an older version before asking again.
- README screenshots are readable on GitHub's dark theme.

## 0.1.7 (2026-12-06)

- Local summary models (Qwen3.5 9B, Gemma 4 12B) that the app downloads and runs itself with llama-server. Settings recommends what fits this Mac; Intel Macs and Macs with 16 GB or less use a remote model.

## 0.1.6 (2026-12-06)

- Notifications when a recording starts and is saved, after an update, and when an update is available (with automatic updates off).
- No Accessibility prompt at every start. Settings shows the status and a button to grant it.

## 0.1.5 (2026-12-06)

- Logs the permission status at start, to find which permission macOS asks for again after an update.

## 0.1.4 (2026-12-06)

- Long transcripts scroll in their own box.
- Known whisper hallucinations during silence ("Transcription by CastingWords", Amara.org credits, "Thanks for watching") are left out of new transcripts.

## 0.1.3 (2026-12-06)

- A model downloaded or added in Settings shows up right away in the model picker of a meeting.

## 0.1.2 (2026-12-05)

- Default model pickers in Settings are aligned right.
- Windows opened from the menu come to the front.

## 0.1.1 (2026-12-05)

- Automatic updates: the app installs new releases itself (on by default, Settings → Algemeen).

## 0.1.0 (2026-12-05)

- First release.
- ## Download
- `TeamsRecorder-0.1.0.dmg` is a universal build: it runs on Apple Silicon and Intel Macs with macOS 15 or later.
- ## What it does
- Records every Microsoft Teams call automatically, as two tracks: the other participants and your microphone.
- Adds subject and invitees from your calendar, or marks the call as ad hoc.
- Transcribes locally with whisper.cpp or through an OpenAI-compatible API (OpenRouter, OpenAI).
- Summarizes with a local model (Ollama, LM Studio) or a remote one (OpenRouter, OpenAI).
- Launch at login.
- ## Install
- 1. Open the DMG and drag Teams Recorder to Applications.
- 2. The app is not notarized. On first start, open System Settings → Privacy & Security and click **Open Anyway**.
- 3. For transcription: `brew install ffmpeg whisper-cpp`.
- See the [README](https://github.com/soudmaijer/teams-recorder#readme) for permissions and usage.
- 🤖 Generated with [Claude Code](https://claude.com/claude-code)
