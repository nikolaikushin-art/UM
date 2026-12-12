# Unique Motorworks — module report

Date: 12 December 2026 · Scope: web/desktop, iOS, Android, sync backend.

How each item was checked, so nothing is marked done on code reading alone:

- **Web:** automated browser runs at phone (390 px) and desktop (1280 px) widths, plus 285 unit tests. The runs cover sign-in, every section, page errors, horizontal overflow and untranslated keys.
- **iOS:** CI build plus unit tests on every change. Automated screenshots of every main screen on iPhone 17e (small), a Pro Max and an iPad, in LT / EN / RU (`iOS screenshots` workflow).
- **Android:** CI unit tests plus debug/release builds. Automated emulator screenshots on a small phone and a tablet, in LT / EN / RU (`Android screenshots` workflow).
- **Assistant:** the device logic is tested on Linux (Swift and Kotlin harnesses). The server endpoint was tested against the live AI gateway.

Status key:

- **COMPLETE AND VERIFIED:** it works and the check above was actually run.
- **IMPROVED AND VERIFIED:** existed before, was fixed or extended in this round, and was checked.
- **AWAITING EXTERNAL CONFIGURATION:** the code is ready and needs an account, key or approval outside the code.
- **NOT DONE:** not built yet.

| Module | Status | What was done / verified |
|---|---|---|
| Sign-in and device linking | COMPLETE AND VERIFIED | E-mail and password sign-in; studio code links a device; lockout after 5 attempts; consent gate on first sign-in. |
| Passkeys (WebAuthn) | NOT DONE | Needs a WebAuthn server endpoint, an associated domain (iOS) and Digital Asset Links (Android). Planned as the next item; the password login stays in place. |
| Today (dashboard) | IMPROVED AND VERIFIED | Shift timer, money summary, counters, search, low-stock warning. Room added so the Senis button never covers the last row (web, Android). |
| Orders – list | COMPLETE AND VERIFIED | Status filters, search, job cards with progress and amount. |
| Orders – calendar | IMPROVED AND VERIFIED | Day / Week / (Work week on web) / Month / Agenda views, previous/today/next, filters by bay, master and status, create from a slot, drag to reschedule (web), long-press to edit (Android), context menu (iOS), conflict detection on bay and master. Booking can be made for any day, not only today. |
| New booking | IMPROVED AND VERIFIED | Real date field (web) or 14-day choice (Android/iOS), bay/master clash blocking, price-list service picker. |
| Clients | IMPROVED AND VERIFIED | Create and edit on all platforms, validation, duplicate-phone check, profile with vehicles and history, leads list. |
| Team | COMPLETE AND VERIFIED | Staff, shift state and hours, staff and access management, role permissions. |
| Studio – warehouse | COMPLETE AND VERIFIED | Categories, stock levels with minimums, new item, reorder of low items. |
| Studio – service prices | IMPROVED AND VERIFIED | 17 services with stages, duration and VAT. "Price on request" no longer squeezes the service name (Android). |
| Studio – details, appearance, language | IMPROVED AND VERIFIED | LT / EN / RU across the app, including system dialogs on iOS (localised Info.plist and locale). |
| Sync between devices | COMPLETE AND VERIFIED | Neon function, per-studio app key, iPhone / Android / web / desktop share one dataset. |
| Senis assistant | IMPROVED AND VERIFIED | On-device commands with confirm buttons, plus server AI (Neon AI Gateway, Claude Haiku) for free questions, answering in the question's language. Floating button redesigned in brand red on all platforms. |
| Notifications | COMPLETE AND VERIFIED | In-app notifications; Senis reminders announced once. |
| Tablet layouts | IMPROVED AND VERIFIED | Android: the system taskbar no longer covers the action bar or the Senis button. iPad screenshots reviewed. |
| Small phones | IMPROVED AND VERIFIED | iPhone SE-class / 17e: tab bar, Senis button and action buttons no longer overlap. The Android small phone was checked the same way. |
| iOS distribution | AWAITING EXTERNAL CONFIGURATION | TestFlight builds uploaded; the external beta link needs Apple's beta review. App Store v1 needs screenshots and metadata submission. |
| Android distribution | AWAITING EXTERNAL CONFIGURATION | Installable APK built by CI. Google Play needs a Play Console account and a release signing key in repository secrets. |
| Desktop (Electron) | COMPLETE AND VERIFIED | Same web app; builds via its release workflow. |

## Known limits, stated plainly

- Passkeys are not implemented yet (see above).
- The day view on a small phone shows short bookings as compact coloured blocks without text. Tapping one opens the booking.
- The service and warehouse names are the studio's own data in Lithuanian, so they stay in Lithuanian when the interface language changes.

## Security actions for the owner

Rotate these, because they were shared in chat or exposed earlier:

- the admin app password;
- the Apple ID password;
- the App Store Connect API key (.p8);
- the S3 access keys.
