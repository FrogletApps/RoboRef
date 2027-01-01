# Change Log

## Unreleased

- **Layout**: Show side-by-side list and details for Matches, Teams, and Rules on tablets and large screens.

## 2026.12.31+595

- **Adaptive Navigation**: Show a side navigation rail on tablets, foldables, and larger screens.
- **Settings**: Hid the View Source option on iOS.
- **Contact Us**: Automatically copy the support email address to your clipboard if no email app is available.
- **Change Log**: Fixed an issue where unexpected placeholder text could appear in the Unreleased section.
- **Acceptable Use Agreement**: Added an Acceptable Use Agreement option under Settings → About RoboRef and included the developer abuse contact email.
- **Privacy Policy**: Removed a badge from the top right of the web privacy policy page.
- **Settings**: Renamed the Manage tab to Settings and updated its icon to match the home page.
- **Settings**: Hidden sync server settings on live builds - this isn't ready to go as a live feature yet.

## 2026.12.28+554

- **Privacy Policy**: Fixed links in the in-app privacy policy not opening.
- **Privacy Policy**: Made sure all text is readable in dark mode.
- **Fixed bug**: Leaving a shared session now shows the correct number of other connected referees.
- **Event Sharing**: Improved session security and fixed an issue where removed referees could still appear as sharing instead of offline.
- **Notes**: Hide the Report Content option on local-only events and on your own notes.
- **Privacy Policy**: Removed the RoboRef Assistant badge from the top of the web privacy policy.

## 2026.12.27+534

- **Notes**: Reduced vertical spacing between rule pills on mobile devices.
- **Matches**: Match details now only show notes for that match instead of all notes from the event.
- **Sharing**: Shared notes, photos, and referee updates now appear within seconds on connected devices, with automatic fallback when offline or on poor connections.

## 2026.12.26+525

- **Event Sharing Safety**: Added options to report notes to the event admin, review reported notes, and hide other participants in shared events.
- **Fixed bug**: Notes page could get stuck loading after updating the app or sharing an event.
- **Team Schedule**: View a team's match schedule when tapping on a team in the Teams tab.
- **Event Sharing**: Improved note syncing after app updates or rejoining a share so older notes, reports, and photos stay up to date.
- **Matches**: Tap a team from the match list to get more info about that team.
- **Escalate to DQ**: Added a setting to choose how many minor violations recommend escalating to a Major Violation (DQ), with per-event settings that only the host can change for shared events.
- **Notes**: Require at least one rule violation when saving a Minor or Major note.
- **Notes**: Added a warning when saving a note for a team that did not play in the selected match, while still allowing you to save it.
- **Notes**: Added a confirmation warning before saving multiple minor or major violations for the same team and rule in the same match.
- **Notes**: Made Note Type buttons and rule category filters easier to tap.
- **Change Log & Privacy Policy**: Improved text selection and screen reader support.
- **Event Selection**: Fixed text overlapping on event cards when using larger system font sizes.

## 2026.12.20+470

- **Shared Event Links**: Scanning a shared event QR code or opening a RoboRef link now opens directly in the installed Android or iOS app, or falls back to the web app if not installed.
- **Backend changes**: Adding iOS compatability

## 2026.12.20+457

- **iOS Local Network Privacy**: Added iOS Local Network permission description explaining venue LAN sync access (e.g., roboref.local).
- **Incident Photos**: Show a clear inline message when Camera or Photo Library access is disabled in device Settings instead of a generic photo processing error.

## 2026.12.20+442

- **Event Sharing**: Show the host in the Connected Referees list and display a share count of 1 when the host is the only referee in a shared session.
- **Change Log**: Prevent staged unreleased changelog entries from appearing in production iOS, Android AAB, and live Web releases.
- **Localization**: Restrict UI localization to translated English locales to prevent mixed-language system widgets and unintended RTL layouts on non-English devices while preserving regional date and number formatting.
- **iOS Launch Screen**: Replaced the default blank white iOS launch screen with a branded RoboRef splash screen supporting adaptive Light and Dark mode backgrounds.
- **iOS Change Log**: Hid the in-app Change Log option on iOS builds for compliance with App Store regulations.
- **Web App Theme Fix**: Set default to dark mode for platforms that don't support colour switching to prevent flashing
- **Fixed bug**: Sometimes icons wouldn't load correctly

## 2026.12.19+418

- **Default Common Rules**: Updated default Most Common Rule Violations for 2026–2027 V5 and IQ events, configurable per season and program.
- **Page Headers**: Unified the home header with all other pages, removed top-left back icons, and added the clickable RoboRef logo on the left to return home.
- **Navigation History**: Added web browser forward/back and mobile native back-gesture navigation across pages and event tabs.
- **Current Event Banner**: Added a Current Event card with VEX Events Page and Switch Event buttons at the top of the Manage tab.
- **Settings & Manage Layout**: Moved the Appearance section below Sync & Sharing and above About RoboRef.
- **Icon Consistency**: Updated the Notes refresh icon to match Matches and Teams, aligned list chevron icons across Matches, Teams, and Rules, and formatted Match card date/time inline.
- **Light Theme Header & Web Bar Colour**: Matched the light theme app header and web/PWA status and navigation bars to the screen background colour across light and dark modes.
- **Web App Bar Colour**: Matched the web browser/PWA status and navigation bar colour to the screen background in both light and dark modes.
- **Share Join Error Guidance**: Added suggestions to check your internet connection and update to the latest version of RoboRef when joining a share fails.
- **Expired Share Sessions & Background Sync**: Automatically disconnect online share sessions that time out after 30 days of inactivity while keeping all local notes, show a red warning indicator and timeout message on the share menu, force a final sync before leaving or closing a share, and pause sync polling when the app is hidden or paused.

## 2026.12.15+390

- **Team List Display**: Moved team rank to a compact floating top-left badge and replaced the note summary with prioritized color-coded issue pills.
- **Game Manual Update**: Updated 2026-2027 V5RC and VIQRC game manual references to Version 2.2 and migrated links to manuals.vex.com.

## 2026.12.15+385

- **Home event card spacing**: Restored original event card spacing while keeping the 48dp menu touch target.

## 2026.12.14+370

- **Match list layout**: Adjusted layout to look more consistent
- **Dark theme buttons**: Dark theme buttons use the vivid green rather than mint green

## 2026.12.13+360

- **New/Edit Note Rules List**: Dynamically show between 2 and 6 rule chips based on available screen space to avoid scrolling.
- **Label changed**: Renamed "Rule Violations" to "Most Common Rule Violations" in New/Edit Note
- **Notes Badge Consistency**: Renamed the "MAJOR VIOLATION" badge on notes to "MAJOR".
- **Color Contrast & Alliance Labels**: Improved text and badge color contrast across light and dark themes, and added explicit RED/BLUE alliance badges in the match details sheet.
- **Text Scaling Accessibility**: Respect OS font scaling on the Home and Share screens and wrapped Note Type options into chips on narrow or enlarged-text screens.
- **Accessibility**: Improved Web/PWA accessibility (like respecting reduced motion preferences.)
- **Touch Target Sizes**: Enlarged touch targets on Home event menus, Event Share copy code, Rules disclaimer dismiss, and Match Details Add Note buttons, and added descriptive tooltips to recent event menus.
- **Match Details Add Note Alignment**: Vertically centered the Add Note button when space allows and moved it up when violation pills wrap underneath.
- **Backend changes**: Updated how the application is deployed

## 2026.12.12+350

- **Notes for Judges**: Added a "For Judges" toggle on incident notes with a badge on note cards and a filter on the Notes tab.
- **Consistent Filter & Sort Pills**: Unified the pill color and compact size across the Matches, Teams, and Rules tabs.
- **Update Settings UI**: Hid the Language dropdown and switched the VEX Events link and sync settings info

## 2026.12.10+348

- **Cancel Note Button**: Added a Cancel button to the New and Edit Note sheets, and renamed the save button to "Save Changes" when editing.
- **Match Type Filters**: Added Practice, Qualifications, and Finals filters to the Match Schedule, shown only for match types present in the schedule.
- **Compact Mobile Event Filters**: Reduced extra vertical padding between stacked event filters on mobile devices while preserving full touch target sizes, and allowed filter groups to share lines whenever space permits.
- **Screen Reader Accessibility**: Added descriptive screen reader labels, live status regions, QR image descriptions, merged rule/filter row controls, and excluded decorative images and sheet drag handles across the app.
- **Photo Counter & Limit Notice**: Hidden the photo counter when no photos are attached and displayed an error message when attempting to exceed the 20-photo limit.
- **Visible Sheet Warnings**: Displayed missing team number and photo warnings inline inside the Add Note sheet and status notices inside Event Sharing so they are never hidden behind bottom sheets.
- **Note Sheet Status Bar Fix**: The New/Edit Note sheet no longer extends behind the Android status bar and camera cutout.

## 2026.12.6+333

- **Event Date Filter & Layout**: Added a date range picker to the Pick An Event screen (defaulting to today with no end date), added responsive single-line/stacked event filter layout with separators, and simplified the event count summary.

## 2026.12.3+327

- **Minimisable Event Search & Filters**: Added independent Search and Filters toggle buttons in the Pick An Event top bar so each section can be shown or hidden separately on smaller screens (with search hidden and filters shown by default).
- **Search Prompts & Page Titles**: Simplified search bar prompts across Events, Matches, Teams, Notes, and Rules, and updated the Teams and Notes page titles to "Teams" and "Notes".

## 2026.11.30+323

- **Photo Attachments**: Attach up to 20 compressed photos per incident note (works offline and syncs across shared event devices, with EXIF metadata stripped and automatic 60-day server cleanup).
- **Privacy Policy**: Updated the privacy policy for optional camera/photo library access and 60-day photo retention.

## 2026.11.29+317

- **Multiple Existing Shares**: Updated the share conflict warning to display all active share sessions when more than one exists for an event.
- **Security fix**: Fixed an issue that could let users join without a sharing code

## 2026.11.29+315

- **Event Sharing Screen Layout**: Improved the layout of the event sharing screen for better usability

## 2026.11.28+312

- **Rename Referees from Sharing Screen**: Referees can now change their own name from the Event Sharing screen, and session admins can rename any connected referee.
- **Duplicate Referee Name Numbering**: Automatically appends a non-editable number (e.g., `Head Referee - 1`, `Head Referee - 2`) when multiple referees share the same name.
- **Live Referee Name Updates**: Updating a referee's display name now updates their name across note creation and edit history.
- **Note Edit History**: Preserved the original note creator when editing notes, displayed "Created by" and "Last edited by" attribution, and added a button to view the full log of edits.

## 2026.11.26+303

- **Settings Version & Debug Info**: Replaced the `RELEASE` badge with `RoboRef`, added the connected server's name and version underneath, and added a single `Copy Info` button that copies versions and diagnostic details.

## 2026.11.22+301

- **Team List Sorting & School Info**: Added sort options by team number, rank, team name, and school, plus school display and search in the team list.

## 2026.11.21+295

- **Match Schedule Refresh**: Fix duplicate matches on refresh and keep changed matches with notes as `(Old schedule)`.
- **Edit Notes**: Added the ability to edit saved incident notes and sync updates across connected devices.
- **Web Path URLs**: Enabled clean path URLs (e.g. `/privacy`, `/changelog`, `/settings`, `/events`, `/share`, `/rules`, and `/event/<SKU>`) for direct web access and navigation.
- **Fix duplicate matches**: Fix for duplicate matches appearing on an event after a refresh.
- **Contact Us in Settings**: Added a Contact Us button beneath Privacy Policy in Settings with developer email (`dev@roboref.app`) and link to the RoboRef GitHub issues page.
- **Backend Changes**: Some changes under the hood to help with other future projects!

## 2026.11.12+263

- **Multi-Select Event Filters**: Added multi-select support for program, region (via the **Enable Multiselect** option under region search), and state/province filters on the Events selection screen.
- **Country & Division Event Filtering**: Fixed overly broad substring matching so country and state/province filters only match events in the selected region (e.g., preventing Australian New South Wales events from appearing under United Kingdom).

## 2026.11.8+261

- **Match Details Sheet**: Tapping a match now displays the full match name, per-team note type and rule violation counts, and direct "Add Note" buttons for each team in the match.
- **Internationalization (i18n) Support**: Extracted all user-facing strings into localization catalogs (`ARB`), added a Language selector in Settings, and added localization hooks for VEX game manuals and documentation assets.

## 2026.10.26+259

- **Event Sharing Fix**: Fixed a "Null check operator used on a null value" error when sharing an event on devices with an older local database schema.
- **Search Clear Buttons**: Added clear buttons to some search bars.
- **Accessibility Improvements**: Added descriptive tooltip labels some buttons.
- **Update Dependencies**

## 2026.10.24+228

- **Team Search Clear Button**: Added a clear button with tooltip to quick-clear search queries in the team list screen.
- **Web Loading Screen**: Removed initial "Starting referee assistant..." text when loading the PWA.
- **Match Schedule Reloading**: Fixed match schedule refresh when an event was initially loaded before schedule generation, auto-fetch missing schedules on event open, and added a "Check for Schedule" button to the empty schedule screen.

## 2026.10.20+202

- **App Startup & Splash Screen**: Added branded native Android splash screen and web preloader with retry watchdog to prevent blank white screens during cold start.
- **Game Rules Manual Update**: Updated V5RC and VIQRC game rules reference to Version 2.1.
- **Performance Optimisation**
- **Update Dependencies**

## 2026.10.18+197

- **Match Schedule Layout**: Display field name at the top right and localized date (without year) and time at the bottom right of each match card, keeping the match number and team alliances compact on the left.

## 2026.10.16+179

- **Refresh Matches & Teams**: Added reload icon in the AppBar and pull-down gesture to refresh matches and teams lists with an animated indicator.
- **Event Share Icon & Status Badge**: Replaced the admin shield/cloud icon in the event header with a persistent share icon with live participant count badge and status indicator.
- **Settings Version Layout**: Made version display and copy button responsive on smaller devices to prevent cutoff.
- **GitHub Repository Link**: Added link to RoboRef GitHub repository in Settings.
- **Security update**: Added CORS restrictions
- **Update Dependencies**

## 2026.10.15+166

- **Update Dependencies**

## 2026.10.13+165

- **App Display Name**: Set the launcher and display name to "RoboRef" on Android and iOS.

## 2026.10.11+157

- **Section Dividers**: Added dividers between all sections in the Settings and Manage & Sync pages.
- **Settings Layout**: Removed Advanced Settings label, moved Sync & Sharing above Event Information, and added divider before About RoboRef.
- **Event-Scoped Sync Server**: Removed Sync Server Configuration from the main settings page. Sync server settings are now saved per event and only visible on the event manage page when sharing is enabled, with configuration control reserved for the share admin.
- **Change Log & Version Display Moved**: Moved the Change Log and app version display into the Settings "About RoboRef" section, and removed Change Log from the home screen quick actions.

## 2026.10.10+156

- **Referee Name Synchronization**: Updating your referee name now updates across connected shared events for all referees.
- **Referee Name History**: Added info button to connected referees section to view previous names for referees at an event.

## 2026.10.05+155

- **Manage Page Updates**: Renamed "About" to "About RoboRef" and added "Event Information" section with link to VEX Events page.
- **Experimental Features Setting**: Added an Experimental Features toggle in Settings for local and test deployments to gate local data import buttons.
- **Game Rules V2 Updates**: Updated V5RC and VIQRC game rules to Version 2.0.
- **Update Dependencies**

## 2026.9.20+115

- **Empty State Icons**: Updated empty state placeholder icons to match bottom navigation tab icons.

## 2026.9.7+114
- **Dismiss Rules Disclaimer**: Made the rules disclaimer banner dismissable per event.
- **Update Icons**: Updated some icons to better match what they do.

## 2026.9.6+112

- **UI Terminology**: Renamed "Log Incident" to "Add Note" and simplified incident-related labels throughout the app.
- **Note Types**: Replaced severity selector with Note Type picker (General, Minor, Major, Inspection, Disabled) with consistent sizing that no longer overflows on small screens.
- **VE Event Support**: Added compatibility for `VE-` tournament event codes (like `VE-IQ` and `VE-V5`) and 5-digit event identifiers.
- **Default Sync Server**: Live deployments and Android app now default to the Cloud Server (roboref.app).
- **Cached Event List**: Load event data from local cache with automatic background updates when online.
- **Android Adaptive Icon**: Fixed the app icon on Android
- **Update dependencies**

## 2026.9.4+107

- **Backend changes**: Adding Android support

## 2026.9.2+102

- **Added Privacy Policy**: Viewable in the app and web version.

## 2026.9.1+1

- **Background Sync Polling**: Automatically checks for remote note updates every 60 seconds and on app resume.
- **Team Rankings**: Display tournament rankings in the icon avatar on the teams page.

## 2026.8.31+80

- **Bugfix**: Join links generated in test environment now correctly link to test.roboref.app.

## 2026.8.31+1

- **Secure Event Sharing**: The default is local only notes, but event data can be shared.
- **Rules Disclaimer**: Added disclaimer banner
- **Rules UI Cleanup**
- **Match UI Cleanup**
- **Improved note taking**: All rules can be selected and added to a note.
- **Update dependencies**

## 2026.8.27+1

- **Consistent Match Naming**: Standardized VEX IQ and V5 match labels to Qualification and Finals across schedules and imports.
- **Fix Match Sorting**: Matches display in chronological order
- **Fix Team Sorting**: Smaller team numbers show first (eg 99X before 101F)
- **Note Reporting Improvements**
- **Misc UI Improvements**

## 2026.8.26+1

- **Search Improvements**
- **Fixed Event Filters**: Can search by event type or region, with selected filters remembered across app sessions.
- **Fixes for testing locally**
- **Theme Improvements**: A new colour scheme with light and dark modes.

## 2026.8.25+1

- **Misc backend updates**

## 2026.8.24+1

- **Rename to roboref.app**: FYI is a bit of a mouthful - who'd want that in their app's name 😉
- **Misc UI Improvements**
- **Search Upgrade**: Can request more search results
- **VEX Events API Integration**

## 2026.8.23+1

- **Clean-Slate Rebuild**: Complete ground-up rebuild using Flutter & Dart.
