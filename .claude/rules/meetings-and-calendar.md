---
paths:
  - "Sources/TeamsRecorderCore/CalendarMeeting.swift"
  - "Sources/TeamsRecorderCore/Graph*.swift"
  - "Sources/TeamsRecorderCore/Teams*.swift"
  - "Sources/TeamsRecorder/Graph*.swift"
  - "Sources/TeamsRecorder/CalendarLookup.swift"
  - "Sources/TeamsRecorder/RecordingController.swift"
  - "Sources/TeamsRecorder/UpcomingMeetings*.swift"
  - "Sources/TeamsRecorder/OutlookTeamsTab.swift"
---

# Meetings, calendar and Outlook

## Matching a recording to a meeting
- Order: Outlook (when signed in), then the macOS calendar, then ad-hoc.
- With a Teams window title: exactly one meeting whose normalized subject equals, contains or is contained in the title (at least 4 characters).
- Generic Teams titles count as no title (`TeamsWindowTitle.genericTitles`), including the default meeting name "Microsoft Teams-vergadering" / "Microsoft Teams meeting". Otherwise a meeting with its own subject never matches and the call becomes ad-hoc.
- Without a title: exactly one running meeting, Teams meetings first. Joining up to 15 minutes early counts as running.
- `MeetingResolver` waits up to 15 s for the Teams title and 60 s for Outlook before it decides.
- Candidates exclude cancelled, declined, all-day events and events with fewer than 2 people.
- The Teams title is never an attendee. Participants come from the calendar or from the Teams tiles (Accessibility).

## Outlook (Microsoft Graph)
- Default sign-in: the Microsoft Office client (`d3590ed6-52b3-4102-aeff-aad2292ab01c`) with device code and scope `https://graph.microsoft.com/.default offline_access`. Explicit scopes fail with AADSTS65002 for that client.
- `calendarView` requests send `Prefer: outlook.timezone="UTC"`. This affects transport only; the UI shows local time. Follow `@odata.nextLink`, at most 10 pages.
- `$select` includes `onlineMeeting` for the join link.
- Only `invalid_grant`, `interaction_required` or `invalid_client` mark an account "Meld opnieuw aan". The account stays in the list until the user signs in again or signs it out. Other errors change nothing.
- Several accounts: `GraphAccountList` in UserDefaults (`graphAccounts`, no secrets), one refresh token per account in the Keychain under its own `keychainKey`. Each account stores the client ID and tenant it signed in with, so changing the choices in the tab never signs anyone out.
- Signing in the same person again (same name, case ignored) replaces the old record and removes its token.
- Calls and "Aankomend" read all accounts at once and merge with `GraphCalendar.merged` (same subject and start minute counts once).
- Errors stay per account (`GraphSession`): `requiresSignIn` marks only that account "Meld opnieuw aan"; a 429, network or Keychain error marks nothing. The token is read from the Keychain at use time, so a refused read at launch is retried later.
- The single sign-in of older versions migrates to the first account and keeps its Keychain entry `graph-refresh-token`.
- Show the signed-in account. Fetch it from `/me` after every sign-in path.

## Upcoming meetings
- Today's meetings that have not ended, from Outlook and the macOS calendar. The same title plus start minute counts once; Outlook wins.
- The join link comes from Graph `onlineMeeting.joinUrl` or from a `teams.microsoft.com` link in the event text.
- Read the calendars when the window opens and every 5 minutes; drop ended meetings every minute.
- A meeting that is recorded or being recorded leaves Aankomend (`UpcomingMeetings.notRecorded`): same title (matched or Teams title) and the recording started in the meeting or up to 15 minutes before. It shows only under Vandaag.

## Privacy
- Never log meeting titles, participant names or email addresses. Log counts and codes only.
- Never log or show Graph error bodies.
- "Koppel aan agenda" (toolbar of a recording, not while recording): `MeetingLink.candidates` lists Outlook and macOS calendar meetings that overlap the recording (from 15 min before its start), once each. `MeetingLink.suggested` preselects what the matcher picks with a generic Teams title counting as none. `RecordingMetadata.link(to:)` takes organizer and invitees, sets isAdHoc false, and takes the meeting title unless you typed one yourself.
- Invitees carry `role` (required/optional) and `response` (accepted, tentative, declined, noResponse; raw value "none") from Graph `type`/`status.response` and EventKit `participantRole`/`participantStatus`. Never write `.none` for a response: it is Optional.none. `Participant` equality is name and email only, so the organizer is found among invitees whatever the role. Older recordings without these fields load with nil.
- The invitation text comes from Graph `body` (asked as plain text with `outlook.body-content-type="text"` in the Prefer header) or EventKit `notes`, cleaned by `InvitationText` (Teams block between underscore rules and Teams lines removed). It is stored as `RecordingMetadata.invitationText` when a call is matched or linked, shown under "Beschrijving", and given to the summary prompt (at most 3,000 characters) as context, not as what was said. Never log it; log counts only.
