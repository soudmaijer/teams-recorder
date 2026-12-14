---
paths:
  - "Sources/TeamsRecorder/**/*.swift"
  - "Resources/Localization/**"
---

# UI design

## Settings
- Every on/off setting is a `Toggle` (switch). This includes permissions: no "Grant" or "Repair" buttons.
- Each Form section has a title. Do not put untitled text at the top of a tab.
- Speak the user's language. No protocol or vendor jargon (no "Microsoft Graph", "device code", "scope") in normal text.
- Results of a test or check: one short line ("Gelukt", "Mislukt"). Technical output goes behind a collapsed "Details" `DisclosureGroup`.
- Never claim a state the app has not checked. Example: show "Laatste controle: <datum>", not "Je hebt de nieuwste versie".
- A choice the app can make itself offers "Automatisch (aanbevolen)" as the first option and default, with one caption line saying what it does and when to pick another option.
- Order options by what most users need. The recommended option comes first, without labels such as "(fallback)".

- Choices with three or more options use a menu picker (dropdown), not a segmented control. Example: Thema (Systeem, Donker, Licht).

- Errors show as `ErrorView`: one red line with the title (from `AppError.from`, which maps known failures to a clear title and a fix), the fix below it in grey, then bordered small "Details" (the redacted detail, collapsed) and "Kopieer" buttons. Never show `localizedDescription` or raw tool output as the message. Every shown error is also recorded in `ErrorLog`.
- Settings tab "Foutlog" (`ErrorLogTab`, last tab): rows with time, area pill, title and fix, newest first; a selected row shows its detail in a "Details" section; small "Alles kopiëren" and "Wis" buttons in the "Fouten" section header, privacy note as its footer. It keeps 200 entries without meeting titles, names, transcript text, prompts, keys or response bodies (HTTP errors keep only the status code).

## Empty states and disabled actions
- A tab without content explains why, and what the user does next (which button, which tab).
- A button that cannot work now is disabled, and the text says why. Example: Summarize is off while transcribing.

## Detail view
- Metadata lines are one line. Use capsule pills for values (model, detected languages of a transcript, language of a summary), then the date and a "Toon in Finder" link. Secondary detail (where a model ran) goes in a tooltip.
- Actions on a finished transcript or summary ("Sprekers" with `person.2` on a transcript, "Opnieuw" with `arrow.clockwise`, then "Kopiëren") sit at the end of the metadata line, bordered and small. Progress and errors of a new run sit between that line and the box, because the box reaches down to the player. The first run ("Transcriberen…", "Samenvatten…") stays a regular button while there is no result.
- Languages are shown once per transcript, not per speaker.
- The audio player sits below the scroll area in a `VStack(spacing: 0)`, never as an overlay or safe-area inset over content.
- While the own Teams tile says "Gedempt"/"Muted" (read each second), the microphone track records silence (same length, so tracks stay aligned) and the Microfoon row in "Opgenomen kanalen" shows "Gedempt in Teams: microfoon wordt niet opgenomen" in orange. Unknown mute state records normally.
- The mute state comes from the button with AXDOMIdentifier "microphone-button" (its text in `TeamsMuteLabels`: nl, en, de, fr, es; de/fr/es not verified live), with the own tile as fallback. A button whose text matches no language shows "Dempstatus onbekend: microfoon wordt gewoon opgenomen" and records normally. Never log or show label text or names.

## Sidebar
- "Aankomend" (today's meetings that have not ended) sits above the recordings and hides while searching.
- Read on window open, after an Outlook sign-in, every 5 minutes, and via the refresh button in the window toolbar (it also reloads the recordings).
- More than 5 meetings: show the first 5 and a "Toon alle N" / "Minder tonen" link.
- A running meeting shows "Nu bezig". Selecting an upcoming meeting shows details and "Deelnemen in Teams" when a join link exists.

- Prefer placing fixed controls next to scrolling content (a `VStack` under the list) over floating them on top. The sidebar's Instellingen row sits under the list and shares the sidebar background. The copy button sits at the end of the metadata line above the text box, never over the text. Borderless buttons only on a still background.

## Dialogs
- Dialogs opened from Settings (for example the update dialog) float above all windows (`window.level = .floating`).

## Screenshots
- `--screenshots` uses made-up demo data only (for example "Sanne de Boer"). Calendar and account reads are off in that mode.
- The transcript and summary box grows down to just above the player: `FitsPane` measures the box top in the scrolling content (`TextBoxHeight.space`) and takes the pane height minus that top and the 24 pt bottom padding (at least 300 pt). Never estimate the space above the box by hand. The progress of a new run sits top right on the line with the buttons; an error sits between that line and the box. Nothing goes under the box, else it ends up under the player.
- After a Keychain read that took 0.5 s or more (`SystemDialog.probablyShown`), a dialog was shown: `KeychainStore` activates the app and brings its visible window back, because without a Dock icon macOS leaves it behind the previous app.
- The summary focus is a text area (`FocusEditor`): label and explanation above, a bordered box of about three lines below, placeholder inside it.
- "Vervangen" (text.magnifyingglass) sits on the summary's button line before Opnieuw: `ReplaceDialog` with Zoek, Vervang door, Alleen hele woorden (on by default), case ignored, a live count; Vervang alles is enabled only with matches (`TextReplacement`).
- Choices that can be long, such as calendar meetings, are rows under each other with a radio icon, not a radio group (a form lays that out side by side).
- No `@State`: the Command Line Tools lack the SwiftUI macro plugin. Use a small ObservableObject (`SheetFlag` for a sheet).
- Downloaded models have "Verwijderen" next to "Gedownload" (`RemoveButton`), with a confirmation that names the space freed. Disabled with the reason as tooltip (`ModelCleanup.Blocker`) for the default model, while any transcript or summary runs, and while it downloads. A chat model stops llama-server first. Parakeet removes only its own folder, never the speaker models. "Overige bestanden in de modelmap" lists entries that belong to no model (`ModelCleanup.strayEntries`), hidden files excluded. The app never removes a model by itself.
- Invitees show as `InviteeList`: organizer first, then "Verplicht" and "Optioneel" headings only when someone is optional, each person with a `ResponsePill` (green accepted, orange tentative, red declined, grey no response).
- Providers have "Verbinding testen" (`ProviderCheck`): OpenRouter GET /key (its /models answers 200 without a key), others GET /models, with the key as Bearer. Shows connected with the model count, refused key, unknown address, error status or unreachable; the body is only counted, never shown.
- Provider fields: label left, bordered field left-aligned, URL and key monospaced. `ProviderInput.cleaned` removes spaces and line breaks from URL and key while typing or pasting, and from keys stored earlier when they load. The key field hides the key with an eye toggle and shows a summary below ("sk-or-…abcd · 73 tekens") so you see which key it is and that it is complete.
- Providers speak `chatCompletions` (OpenAI-compatible) or `anthropicMessages` (`POST {base}/v1/messages`, base as in the Anthropic SDK, `anthropic-version: 2023-06-01`, `x-api-key`). An optional "Extra sleutel-header" sends the key in a header of its own too (gateways that want `api-key`). Anthropic providers are not offered for transcription. Its connection test POSTs `{}`: 401 means a refused key, 400 means the key works.
- Everything sent to a model is English: default instructions (`SummaryPrompt.englishInstructions`, also in a Dutch app), meeting details, part, combine and review prompts. Only `SummaryLanguage.sentence` sets the output language. Unedited earlier defaults (Dutch or English) resolve to the English default; edited instructions stay. Transcript labels can be "Ik"/"Anderen" or "Me"/"Others"; the rules name both.
- Anthropic connection test: with a summary model for the provider it asks one token from that model (gateways check the key per model); without one it POSTs `{}`. A refused key shows its status code. A base URL with "anthropic" in its path (or api.anthropic.com) sets the API by itself; `/v1`, `/v1/messages` or a trailing slash in the base URL still give the right address.
- Every text field in a Form uses `InputField` (label left, bordered left-aligned box) or `InputBox` (box only, for rows with their own buttons). A bare Form `TextField` shows borderless right-aligned text that does not read as an input. The editable recording title is the one exception (plain large title).
- Default instructions: section headings are written in the summary language (no "exactly these headings"), and `SummaryLanguage.sentence` tells the model to translate the given headings too, also for edited instructions. Rules include separate bullets: make nothing up, do not expand abbreviations or explain unknown terms, do not guess names.
- Provider API "Automatisch" is stored as `api == nil` (also for providers saved before): `Provider.kind(for: model)` takes the base URL first (`ProviderAPI.detected`), then a bare `claude-…` model ID means Anthropic, else OpenAI-compatible. `anthropic/claude-…` (OpenRouter style) stays OpenAI-compatible. The picker shows what Automatisch resolves to for the first summary model. A chosen API always wins.
- App icon: `Resources/AppIcon.icns` (graphite), drawn by `scripts/make-icon.swift` and built with `scripts/make-icon.sh` (variants: indigo, graphite, ocean, light, bubble). `build-app.sh` copies it; `Info.plist` names it in `CFBundleIconFile`. Regenerate the icns after changing the drawing.

## Errors
- New errors always go through `AppError` and the error log (`ErrorView`). Never show a raw `localizedDescription`.
- Never log names, titles, transcript text, keys or response bodies.
