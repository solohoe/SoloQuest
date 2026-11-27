# Project status

## Productivity expansion, milestone 1

Added civil-date recurrence for one-time tasks, weekdays and weekends, weeks and months, quarters and years, alternating workweeks and month-position rules. Added end dates, explicit date exceptions, future schedule viewing and duplicate-safe repeat actions. Schema 7 preserves earlier recurrence revisions and quest progress. [Simulator run 10](https://github.com/solohoe/SoloQuest/actions/runs/46062172414) compiled the app and widgets, passed 32 unit and 2 UI tests, and uploaded the simulator build.

Continuation, rescheduling and unfinished-task policies are the next core productivity milestone. History-dependent recurrence, holiday sources, routine templates, profiles and the remaining priorities are tracked in ROADMAP.md.

## Phase 7 personal beta preparation

Added validated local backup export and restore, a confirmation before replacement, and permanent on-device deletion. Backups preserve saved data and omit in-progress timers. Added an app icon based on the supplied shield design, privacy manifests, file protection, and accessibility-size layouts for quest navigation and inventory. VoiceOver and physical-device verification are pending.

Added a manual GitHub Actions workflow for an App Store-signed archive and optional internal TestFlight upload. Both jobs have independent authorization gates. Signing credentials have not been configured and signed builds have not run. See DEPLOYMENT.md for Windows setup and the steps that require user approval.

## Verification

Phase 6 passed 24 unit tests and 2 UI tests in [simulator run 8](https://github.com/solohoe/SoloQuest/actions/runs/46059614278). [Phase 7 simulator run 9](https://github.com/solohoe/SoloQuest/actions/runs/46061113863) compiled the app and widget extension, passed 27 unit and 2 UI tests, and uploaded the simulator build. Windows checks also passed for app icon metadata, privacy manifest syntax, and synthetic provisioning profile validation. Backup tests cover saved-data round trips, invalid and future backups, legacy data, and deletion. iPhone verification, signing and distribution are still pending.

## Scope and deployment

SoloQuest remains offline by default. The system Files picker can export a backup to a location you choose. Automatic iCloud and CloudKit synchronization remain optional future work. Public App Store release remains a separate milestone requiring explicit authorization.
