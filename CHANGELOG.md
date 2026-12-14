# Changelog

Wat er per versie veranderd is. De nieuwste versie staat bovenaan.

## 0.8.3 (2026-12-14)

- Verbindingstest bij Anthropic-gateways vraagt één token aan je samenvattingsmodel, zodat gateways die per model controleren niet meer "sleutel geweigerd" geven. Een geweigerde sleutel toont de foutcode.
- Een basis-URL met "anthropic" erin kiest vanzelf de Anthropic-API. Een slash, `/v1` of `/v1/messages` aan het eind maakt niet meer uit.

## 0.8.2 (2026-12-14)

- Providers: knop "Verbinding testen" controleert het adres en de API-sleutel.
- Providers: spaties en enters verdwijnen uit de basis-URL en de sleutel; onder de sleutel staat welke het is en hoe lang.
- Providers: ondersteuning voor de Anthropic Messages API, voor Anthropic en gateways die het doorgeven.
- Providers: de sleutel kan ook in een eigen header mee (bijvoorbeeld `api-key`); "Wordt verstuurd" toont welke headers meegaan.
- Samenvatting: de instructies en alle tekst naar het model zijn Engels; de samenvatting komt in de taal die je kiest.

## 0.8.1 (2026-12-14)

- Het venster voor een update toont wat er nieuw is sinds jouw versie.
- Na een update staat in Instellingen › Algemeen de knop "Wat is er nieuw".
- Nieuw: CHANGELOG.md met alle versies. De release notes op GitHub verwijzen ernaar.

## 0.8.0 (2026-12-14)

- Deelnemers staan onder Verplicht en Optioneel, met hun antwoord op de uitnodiging: geaccepteerd, voorlopig, afgewezen of geen reactie.
- De beschrijving van de uitnodiging staat bij de meeting, zonder het Teams-blok. Een opname bewaart hem, en de samenvatting gebruikt hem als context.

## 0.7.1 (2026-12-14)

- Verwijder gedownloade modellen die je niet meer gebruikt, in Instellingen. Het standaardmodel en modellen tijdens een transcript of samenvatting zijn beschermd.
- Losse bestanden in de modelmap, zoals een afgebroken download, kun je ook verwijderen.

## 0.7.0 (2026-12-14)

- Nieuw experimenteel lokaal model: Qwen4 35B-A3B (Macs met 48 GB). Het leest een lange meeting in één keer in plaats van in delen. Op een synthetische training van 2 uur 45 was het vier keer sneller dan Gemma 4 12B, en het vond de feedback van alle vijf studenten.
- Vereist llama.cpp 1.1.1 of nieuwer: `brew upgrade llama.cpp`.

## 0.6.0 (2026-12-13)

- Koppel aan agenda: koppel een opname achteraf aan een afspraak uit Outlook of de agenda van je Mac. De opname krijgt de titel en deelnemers.
- Zoek en vervang in een samenvatting, bijvoorbeeld voor een verkeerd verstane naam.

## 0.5.2 (2026-12-12)

- Een samenvatting die in delen is gemaakt, wordt nog één keer gecontroleerd: namen en rollen gelijk, geen tegenstrijdigheden of dubbele onderwerpen. Een controle die inhoud kwijtraakt, wordt niet gebruikt.

## 0.5.1 (2026-12-12)

- Het focusveld bij Samenvatten is een tekstvak van een paar regels.
- Na de vraag van de sleutelhanger komt het venster weer naar voren.

## 0.5.0 (2026-12-12)

- Samenvatten heeft een optioneel veld Focus, bijvoorbeeld "feedback per student". Opnieuw vult het weer in.
- Lange meetings die in delen gelezen worden, geven namen en rollen door van deel naar deel.
- Het venster zegt wanneer het gekozen model een meeting in delen leest.

## 0.4.10 (2026-12-12)

- Sprekers benoemen bewaart alle namen, ook als een spreker leeg blijft.

## 0.4.9 (2026-12-12)

- Een meeting wordt ook herkend als Teams het venster "Microsoft Teams-vergadering" noemt.
- Bij Samenvatting staat de uitleg boven de knop Samenvatten.

## 0.4.8 (2026-12-10)

- Het transcript- en samenvattingsvak stopt netjes boven de speler.
- De voortgang van Opnieuw staat rechtsboven, naast de knoppen.

## 0.4.7 (2026-12-10)

- Korte regels zonder herkende spreker heten Onbekend, in grijs.
- Het transcript- en samenvattingsvak groeit mee met het venster.

## 0.4.6 (2026-12-10)

- Zonder headset vangt je microfoon de anderen op. Die dubbele regels laat het transcript nu weg.

## 0.4.5 (2026-12-10)

- Een meeting die je opneemt of al hebt opgenomen, staat niet meer ook onder Aankomend.

## 0.4.4 (2026-12-10)

- Lokale Whisper zet elke regel op de juiste tijd: de app zoekt zelf de stukken spraak en transcribeert ze apart. Een zin staat niet meer minuten te vroeg door gemompel ervoor.
- Bestaande transcripten krijgen een geschatte correctie; klik op Opnieuw voor de exacte tijden.

## 0.4.3 (2026-12-10)

- De knop Sprekers staat naast Opnieuw en Kopiëren boven het transcript.
- In Details staat de opname bovenaan.

## 0.4.2 (2026-12-10)

- Iedere spreker in het transcript heeft een eigen kleur.
- Zinnen die Whisper over twee regels verdeelde, staan weer op één regel.

## 0.4.1 (2026-12-10)

- De knop Opnieuw staat nu naast Kopiëren, bij het transcript en de samenvatting.

## 0.4.0 (2026-12-10)

- Meerdere Outlook-accounts: voeg accounts toe in Instellingen › Outlook / Teams. Agenda's worden samengevoegd; je huidige aanmelding blijft staan.
- De samenvatting toont de taal waarin hij is geschreven.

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

- Aanmelden bij Microsoft is betrouwbaarder: een vreemde lokale aanvraag breekt het niet meer af.
- Token wordt automatisch ververst; duidelijkere foutmeldingen.
- Lange transcripties verliezen geen tekst meer.
- Stiltes op het eigen spoor (***) verdwijnen uit het transcript.
- Een lopende call kan je weer opnemen; geen lege opname meer na ophangen.

## 0.3.1 (2026-12-08)

- Outlook / Teams: Microsoft Office als fallback-app, met Device code. Voor organisaties die Graph Command Line Tools blokkeren (fout AADSTS50105).

## 0.3 (2026-12-08)

- Automatisch model: Parakeet voor Engels, Whisper voor andere talen, met taalherkenning per spoor.
- Onder het transcript staan per spoor de taal en het model.

## 0.2.3 (2026-12-08)

- Fix: lange transcripties met Whisper bleven hangen.
- De voortgang toont het percentage over beide sporen.

## 0.2.2 (2026-12-08)

- Outlook / Teams toont met welk account je bent aangemeld.
- Azure CLI is geen keuze meer.
- Afspraken voor de hele dag tonen 'Hele dag'.

## 0.2.1 (2026-12-08)

- Outlook / Teams: kies de app (Graph Command Line Tools, Azure CLI of eigen), de tenant en de inlogmethode (browser, venster of device code).
- Na een stop met de hand: 'Deze call toch opnemen'.
- Stopknoppen in het menu in een eigen blok.

## 0.2 (2026-12-08)

- Transcript toont de herkende sprekers: Ik, Spreker 1, Spreker 2 enzovoort.
- Een hernoemde meeting wordt geen sprekernaam meer.
- Nieuw tabblad Outlook / Teams in Instellingen: inloggen bij Microsoft Graph en testen.

## 0.1.47 (2026-12-08)

- De samenvatting begint even hoog als het transcript.

## 0.1.46 (2026-12-08)

- De app gebruikt nu de Liquid Glass-stijl van macOS.

## 0.1.45 (2026-12-08)

- Sprekers benoem je in een eigen venster. 'Gemaakt op …' staat onder de titel van Transcript en Samenvatting.

## 0.1.44 (2026-12-08)

- Fix: oude ad-hoc opnames tonen niet meer 'Deelnemen aan vergadering' als titel en sprekernaam.

## 0.1.43 (2026-12-08)

- Fix: het Teams-deelnemenscherm wordt niet meer als titel en sprekernaam gebruikt.

## 0.1.42 (2026-12-08)

- Opties voor transcriberen en samenvatten in een venster. Spelerbalk: groter, spatie speelt af en pauzeert. Opname stoppen vanuit het venster. Thema: Systeem, Donker of Licht.

## 0.1.41 (2026-12-08)

- Spelerbalk onderaan in elke tab. Instelling om sprekers samen te voegen, ook per meeting.

## 0.1.40 (2026-12-08)

- Venster Over met link naar het issue board. Duidelijkere uitleg bij de samenvatting. Menuoptie 'Teams Recorder stoppen'.

## 0.1.39 (2026-12-07)

- Stilte aan het begin en eind van een opname wordt na de call weggeknipt.

## 0.1.38 (2026-12-07)

- Naadloos wisselen van microfoon: de oude microfoon neemt op tot de nieuwe audio levert.

## 0.1.37 (2026-12-07)

- De opname volgt de microfoon die Teams gebruikt, ook als je tijdens een call wisselt.

## 0.1.36 (2026-12-07)

- Wisselen tussen headset en interne microfoon tijdens een call werkt. Teams-audio houdt de juiste lengte bij een wissel.

## 0.1.35 (2026-12-07)

- Geen crash meer als de headset van formaat wisselt bij het stoppen van een call.

## 0.1.34 (2026-12-07)

- Opnames blijven bruikbaar na een crash. Geen crash meer bij het stoppen van een call met een Bluetooth-headset.

## 0.1.33 (2026-12-07)

- Opname start weer met een Bluetooth-headset in belstand. Audio wordt altijd op 48 kHz opgeslagen.

## 0.1.32 (2026-12-07)

- Instellingen logischer ingedeeld: App, Opnemen en Updates; je naam staat bij Sprekers.

## 0.1.31 (2026-12-07)

- Geen haperende audio meer tijdens een opname: de microfoon herstartte steeds opnieuw.

## 0.1.30 (2026-12-07)

- Controleer op updates in het menu toont een venster: geen update, of de vraag om de update te installeren.

## 0.1.29 (2026-12-07)

- Openen via Spotlight of Finder toont het venster met de opnames.

## 0.1.28 (2026-12-07)

- Geen crash meer als je tijdens een opname een Bluetooth-headset verbindt.
- Teams-audio via een Bluetooth-headset heeft de juiste lengte (niet meer 2 tot 3 keer te snel).

## 0.1.27 (2026-12-07)

- De app neemt de microfoon op die Teams gebruikt, zoals een Bluetooth-headset.
- Kies zelf een microfoon in Instellingen, of tijdens een opname bij Opgenomen kanalen.

## 0.1.26 (2026-12-07)

- Microfoon die niet start (Bluetooth-headset) wordt opnieuw geprobeerd.
- Deelnemers van een ad-hoc call staan er al voor het transcript.

## 0.1.25 (2026-12-07)

- Opname loopt door als je tijdens een call naar een headset wisselt. Lukt dat niet, dan krijg je een melding.

## 0.1.24 (2026-12-07)

- Controle op updates werkt ook als de GitHub-API-limiet bereikt is.

## 0.1.23 (2026-12-07)

- Teams-audio speelt niet meer versneld af na een wissel naar een Bluetooth-headset.
- Tijdens een opname zie je per kanaal het apparaat en een niveaubalk.
- Werkbalk zoals in Notities: tabbladen in het midden, zoeken rechts.
- Meeting verwijderen via rechtsklik in de lijst.
- Controleer op updates vanuit het menu.
- Samenvatting en transcript hebben dezelfde lettergrootte.

## 0.1.22 (2026-12-07)

- Microfoon blijft opnemen als je tijdens een gesprek van apparaat wisselt (headset, AirPods).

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
