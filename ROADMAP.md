# Current priority: productivity-first redesign

First iPhone testing showed the app felt like a game that required productivity. The redesign below takes priority over new RPG expansion. See PRODUCT_VISION.md.

- [x] Priority 1: Rename quests to tasks in all user-facing text, reorder navigation to Home, Tasks, Study, Skills, Character, redesign Home, move settings out of Character and quiet the rewards
- [x] Priority 2: Faster task creation and editing with collapsed advanced options, easier recurrence and continuation, a simpler Study screen, a calmer Focus Mode and quieter notifications
- [x] Priority 3, first pass: Original low-poly RealityKit character with equipment, customization, a rotatable preview and animations
- [x] Priority 3, refinement: Richer faces, hands and feet, 3D boss and pet portraits and widget character art
- [ ] Optional: hand-made USDZ parts to replace generated ones
- [x] Priority 4: Full regression pass, data compatibility checks, widget and timer checks, and an updated iPhone build with approval

## Requested improvements

- [x] Keep a task until done, carrying it forward each day until it is checked off
- [x] Your own task order on Home, with your top three on the Lock Screen widget
- [x] Continue tomorrow keeps the task on today until the day ends
- [x] Everyday tasks in their own Home section, and a choice of which tasks show on widgets
- [x] Log wins through the day and end the day with them
- [x] Project lists for things to do someday, checked off without scheduling

# Personal-use roadmap

| Phase | Acceptance criteria |
| --- | --- |
| 1. Foundation | Native app and widget compile on GitHub Actions. Simulator tests verify persistence, concurrent mutations, onboarding and navigation. A provisioned device verifies the shared store, widget intent and Live Activity. |
| 2. Quests | Daily recurrence and monthly/yearly deadlines, editing, subtasks and parent progress work with preserved history across edits and calendar boundaries. |
| 3. Progression | Custom skills, weighted XP, gold, streaks and health reconcile on reversals with idempotent ledger transactions. |
| 4. Study | Countdown, stopwatch and Pomodoro recover from suspension. Linked quests, rewards, notification behavior and analytics pass the requested scenarios. |
| 5. Character | Original layered art and animations, equipment, inventory, shop, achievements and bosses work with saved progression. |
| 6. iPhone integrations | Home and Lock Screen widgets, App Intents, notifications and Dynamic Island work with real quest and study data on iPhone. |
| 7. Personal beta | Backup and restore, deletion, accessibility and performance are validated. With approval, a signed build is installed through TestFlight. |

# Public-release roadmap

Phase 8 requires explicit approval. Review naming, licensing, privacy, accessibility, device coverage, metadata and current Apple rules, then validate public beta and submission separately. Consider optional sync and localization against product demand.

# Productivity and RPG expansion

The existing app already supplies daily recurrence, monthly and yearly goals, skills, study sessions, shop, bosses, achievements, widgets, Live Activities, backups, and an unsigned macOS build. Expand those systems in order and verify each milestone in CI.

| Priority | Milestones and acceptance criteria |
| --- | --- |
| 1. Core productivity | First ship civil-date recurrence, end dates, date exceptions and duplicate-safe repeat actions. Next add occurrence overrides, continuation, and overdue policies with stable reward IDs. Then ship routines, templates, schedule copy with preview, life profiles, inbox, and morning and evening flows. |
| 2. Advanced productivity | Projects and dependencies, calendar and time blocks, task-linked focus, distraction-free mode, transparent prioritization, forecasting, period reviews and saved searches. Time records must reconcile after corrections. |
| 3. RPG engagement | Skill trees, productivity-driven dungeons, real-life rewards, records, world regions and pets. Reversal and replay must reconcile rewards and damage. |
| 4. Long-term progression | Housing, collection log, prestige and optional seasonal catalog. Keep lifetime history and make cosmetics available without pressure. |
| 5. Ecosystem and release | Calendar and Reminders with explicit sync ownership, Shortcuts, optional HealthKit, accessibility, performance, privacy review and approved physical-device testing. No external permissions are requested by the first milestone. |

## RPG engagement progress

- [x] Skill trees and learning milestones (milestone 1)
- [x] Task and focus driven daily and weekly dungeons (milestone 2)
- [x] Real-life rewards with claim receipts (milestone 3)
- [x] Personal records (milestone 4)
- [x] Adventure world regions (milestone 5)
- [x] Evolving pets (milestone 6)

## Long-term progression progress

- [x] Housing (milestone 1)
- [x] Collection log (milestone 2)
- [x] Prestige (milestone 3)
- [x] Optional seasonal catalog (milestone 4)

## Ecosystem and release progress

- [x] Calendar and Reminders with explicit sync ownership (milestone 1)
- [ ] Shortcuts and App Intents expansion (milestone 2)
- [ ] Optional HealthKit (milestone 3)
- [ ] Accessibility and performance pass (milestone 4)
- [ ] Privacy review and approved physical-device testing (milestone 5, needs user approval)

Calendar recurrence and long-term quest categories are independent. Existing monthly and yearly quests remain deadline goals. Schedule-driven tasks use the occurrence-based Daily area even if they recur monthly or yearly.
