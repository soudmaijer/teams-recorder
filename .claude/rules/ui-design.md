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

## Empty states and disabled actions
- A tab without content explains why, and what the user does next (which button, which tab).
- A button that cannot work now is disabled, and the text says why. Example: Summarize is off while transcribing.

## Detail view
- Metadata lines are one line. Use capsule pills for values (model, detected languages of a transcript, language of a summary), then the date and a "Toon in Finder" link. Secondary detail (where a model ran) goes in a tooltip.
- Actions on a finished transcript or summary ("Sprekers" with `person.2` on a transcript, "Opnieuw" with `arrow.clockwise`, then "Kopiëren") sit at the end of the metadata line, bordered and small. Under the text box only progress, errors. The first run ("Transcriberen…", "Samenvatten…") stays a regular button while there is no result.
- Languages are shown once per transcript, not per speaker.
- The audio player sits below the scroll area in a `VStack(spacing: 0)`, never as an overlay or safe-area inset over content.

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
- The transcript and summary box grows with the window: its maximum height is the pane height minus `TextBoxHeight.spaceAround` (at least 300 pt), passed down as `textBoxMaxHeight`. A short text stays compact.
