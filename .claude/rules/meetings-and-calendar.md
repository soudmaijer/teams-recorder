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
- Without a title: exactly one running meeting, Teams meetings first. Joining up to 15 minutes early counts as running.
- `MeetingResolver` waits up to 15 s for the Teams title and 60 s for Outlook before it decides.
- Candidates exclude cancelled, declined, all-day events and events with fewer than 2 people.
- The Teams title is never an attendee. Participants come from the calendar or from the Teams tiles (Accessibility).

## Outlook (Microsoft Graph)
- Default sign-in: the Microsoft Office client (`d3590ed6-52b3-4102-aeff-aad2292ab01c`) with device code and scope `https://graph.microsoft.com/.default offline_access`. Explicit scopes fail with AADSTS65002 for that client.
- `calendarView` requests send `Prefer: outlook.timezone="UTC"`. This affects transport only; the UI shows local time. Follow `@odata.nextLink`, at most 10 pages.
- `$select` includes `onlineMeeting` for the join link.
- Sign out only on `invalid_grant`, `interaction_required` or `invalid_client`. Other errors keep the account.
- Read the sign-in from the Keychain again when it failed at launch (`reloadSignIn`): after an update the Keychain question can still be open.
- Show the signed-in account. Fetch it from `/me` after every sign-in path.

## Upcoming meetings
- Today's meetings that have not ended, from Outlook and the macOS calendar. The same title plus start minute counts once; Outlook wins.
- The join link comes from Graph `onlineMeeting.joinUrl` or from a `teams.microsoft.com` link in the event text.
- Read the calendars when the window opens and every 5 minutes; drop ended meetings every minute.

## Privacy
- Never log meeting titles, participant names or email addresses. Log counts and codes only.
- Never log or show Graph error bodies.
