# Project status

## Phase 6 iPhone integrations

Added real-data Character, Daily Progress and Next Quest widgets for the Lock Screen and Home Screen. Medium and large Home Screen checklists provide completion controls. The completion intent runs through the shared transaction and checks the date, active schedule and readiness. Widgets refresh after supported mutations and request a timeline reload around local midnight.

Study Live Activities display countdown, stopwatch and Pomodoro phases with subject and skill details. Lock Screen and expanded Dynamic Island controls pause or resume the same saved timer. New Pomodoro phases still wait for a manual start. Notification settings add category controls, quiet hours and a master switch. Configurable daily, weekly and monthly review alerts share the local reminder budget.

## Verification

Phase 5 passed 20 unit and 2 UI tests in [simulator run 6](https://github.com/solohoe/SoloQuest/actions/runs/46057995346). Phase 6 adds shared-store tests for widget completion, stale timelines, timer controls and quiet hours. [Phase 6 simulator run 8](https://github.com/solohoe/SoloQuest/actions/runs/46059614278) compiled the app and widget extension, passed 24 unit and 2 UI tests, and uploaded the simulator build. Physical-device verification of App Group sharing, Lock Screen interactions, Local Notifications and Dynamic Island requires an authorized signed build.

## Storage and deployment

Schema 6 adds notification preferences using existing per-quest and timer alert defaults. Widget extensions access the Release App Group only when provisioned. Current cloud builds are unsigned. Phase 7 includes backup and restore and preparation for a personal TestFlight beta. Paid Developer Program enrollment, credentials and distribution require approval.
