# AGENTS.md

Native macOS menu bar app that records Teams calls, transcribes and summarizes them. See `README.md` for features and architecture.

## Build and test

- Swift 6 with SwiftPM and the Xcode Command Line Tools only. Xcode is not installed.
- No `@State`/`@Observable` macros (no macro plugins without Xcode): use `ObservableObject` with `@Published`, `@StateObject` and `@ObservedObject`.
- Run the tests with `./scripts/test.sh` (extra arguments go to `swift test`). It gives the compiler the macro folder of the Command Line Tools; plain `swift test` fails at random with "plugin for module 'TestingMacros' not found". A failure of the script is a real one.
- Checks without microphone or permissions, also run by `make-dmg.sh`: `.build/debug/TeamsRecorder --check-floating`, `.build/debug/TeamsRecorder --check-audio-formats` and `./scripts/check-keychain-helper.sh`. `--check-responsiveness` measures the UI (use a release build).
- Pure logic lives in `Sources/TeamsRecorderCore` and has tests in `Tests/TeamsRecorderCoreTests`. Every requirement gets a test there. UI and system code lives in `Sources/TeamsRecorder`.
- `./scripts/build-app.sh` builds `build/Teams Recorder.app`, signed with the local certificate.

## Fixing bugs

- Find the cause and prove it before changing code: reproduce it, or show it in the log. A fix for a symptom comes back as the next bug.
- Keep the logic of one subject in one component. Before adding a check or a fallback, look for the place that already decides this, and change it there. The same decision in two places is a bug waiting.
- Decisions go in `TeamsRecorderCore` with a test, also when they are about hardware: use a fake, as `EngineSwitcherTests` does for the microphone.
- When a bug got through, add the test or check that would have caught it.

## Release

- Fix everything that is open first, then release. No release with a known bug that is being worked on.
- Changelog and GitHub release notes are in English.

- Only after the user explicitly approves a version ("push en release 0.1.x"). Approval for one version does not cover the next. Without approval: commit locally and ask.
- Steps: add `## <version> (<date>)` with English bullets for the user at the top of `CHANGELOG.md`, `./scripts/make-dmg.sh <version>` (bundles the changelog), commit "chore: release <version>" (Info.plist and CHANGELOG.md), `git push`, `gh release create v<version> build/TeamsRecorder-<version>.dmg --notes-file <(./scripts/release-notes.sh <version>)`, `./scripts/update-cask.sh <version>` (Homebrew tap in `../homebrew-tap`, repo soudmaijer/homebrew-tap).
- `CHANGELOG.md` is the one source of release notes: the GitHub release gets its bullets plus a link to the file, the app shows it before an update (from GitHub raw, no API) and after one (its bundled copy, Settings › Algemeen › "Wat is er nieuw"). `release-notes.sh` fails when the version has no entry.
- The installed app updates itself from GitHub Releases. Do not kill, replace or install the app in `/Applications` yourself; the user does that.

## Conventions

- The UI is Dutch and English, following the macOS language. Dutch is the development language: the Dutch text is the key. A new UI string needs an entry in both `Resources/Localization/{nl,en}.lproj/Localizable.strings` (same key; a test checks this). SwiftUI literals localize themselves; strings built as `String` use `String(localized:)`. Stored labels (`EngineChoices.localTitle`) and log messages are not localized. README, code, comments and commit messages are English. Conventional commits.
- Keep `README.md` current with every feature. Regenerate screenshots (English) with `swift build && cp -R Resources/Localization/*.lproj "$(swift build --show-bin-path)/" && "$(swift build --show-bin-path)/TeamsRecorder" --screenshots docs/screenshots -AppleLanguages '(en)'`: light, opaque, made-up demo data only (also the user's name). Never run the binary inside `build/Teams Recorder.app` yourself: Gatekeeper shows the user a "not opened" dialog for it.
- Pickers in a Form fill the row (`fillsRow: true`), so they align right.
- Logs that must persist use `Logger.notice`; `.info` is not kept.

## Rules per area

Rules for one area live in `.claude/rules/` and load when matching files are touched: UI design (`ui-design.md`), meetings, calendar and Outlook (`meetings-and-calendar.md`), transcription and summary (`transcription.md`), recording and audio (`recording.md`).

## Architecture decisions

- **Local is built in, not a provider.** Parakeet (FluidAudio, in-process), whisper (`whisper-cli`) and chat models (a `llama-server` the app starts and stops after 5 minutes idle) are grouped as "Lokaal (ingebouwd)". The provider menu has no llama-server preset for that reason.
- **Providers** (`Provider`, tab Providers): OpenAI-compatible servers with name, base URL and a Keychain key (`provider-<id>`). Transcription and summary settings keep models per provider id. An `EngineChoice` is `source` ("local" or a provider id) plus `model`. Old settings migrate in `SettingsMigration`.
- **Recommendations by hardware:** Parakeet on Apple Silicon, whisper on Intel. Local chat models need Apple Silicon and at least 24 GB (Qwen3.5 9B) or 32 GB (Gemma 4 12B). With 16 GB or less: no local chat model.
- **Updater:** checks GitHub Releases at start and every 6 hours, verifies the DMG's signature against the running app's designated requirement, waits during a call, updates only from an Applications folder.
- **Accessibility** is lost after each update (self-signed app). The switch in Algemeen runs `tccutil reset Accessibility nl.sourcelabs.teamsrecorder` and asks again. Never prompt for it at recording start.
- Whisper hallucinations (subtitle credits, closing phrases) are filtered in `Transcript.isKnownHallucination`.

- **Keychain:** macOS ties "Always Allow" to one exact binary, and every update of a self-signed app is another binary. So only `Resources/TeamsRecorderKeychain` reads and writes keys, and that file never changes. Do not rebuild it (`build-keychain-helper.sh` refuses without `--ask-everyone-again`): every user then gets a prompt for each key again. The app talks to it through `KeychainStore` only.

## Safety

- Never send the user's meeting audio, transcripts or API keys to an external service without explicit approval. Live tests use demo audio (`say`) or demo text only.
- Names of real people (participants, colleagues, students from the user's meetings or messages) never go into code, comments, placeholders, tests, docs, the changelog or commit messages. Use made-up names such as "Sanne de Boer", "Mark Jansen" or "John Doe".
- Never click privacy permission prompts on the user's behalf.
