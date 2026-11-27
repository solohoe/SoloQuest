# Project status

## Phase 2 quest management

Implemented daily recurrence, weekday and interval schedules, monthly and yearly deadlines, quest editing, numeric and duration progress, milestones, subtasks, linked goal contributions, pause, skip, excuse, reorder, carry-forward, reminders, and history. The Home tab shows today's quest progress. Completion reversals remove contributions and reopen dependent goals below their targets.

Quests use the existing locked local store with a schema 1 to 2 migration. Current-day schedule edits apply immediately and preserve earlier day revisions. A quest's period stays fixed after creation to preserve its occurrence identity. Pending reminders are rebuilt from the next 48 dates when the app opens or quests change. iPhone notification delivery requires a device check.

## Build and tests

Phase 1 passed the GitHub Actions simulator job on commit fdf9e47 in 3 minutes 4 seconds. Phase 2 adds tests for v1 data migration, recurring dates, linked goals, subtasks and the quest completion flow. Phase 2 simulator results are pending.

## Outstanding

Verify Phase 2 on the simulator and verify reminders on iPhone. Phase 3 introduces custom skills, progression, transaction-backed rewards, streaks and character health. The transactional database, full study system and later platform features remain on the roadmap.

## Deployment

Unsigned simulator builds only. Signed device installation, iPhone integration checks, and TestFlight remain later milestones.
