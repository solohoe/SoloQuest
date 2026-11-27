# Project status

## Phase 4 study and focus

Implemented countdown presets and custom durations, stopwatch, configurable Pomodoro, pause and resume, stop and save, cancel, restart, and skip break. Timestamp-based timers recover after suspension or restart. Pomodoro waits for the next phase to be started explicitly. Permission-based local alerts fire when a timed phase is due. Countdown focus can use the existing Live Activity. Lock Screen and notification behavior require an iPhone check.

Study sessions support custom subjects, notes, manual logging and manual duration correction. Sessions can split XP across skills and count toward daily, monthly and yearly duration quests. Crossing the duration target can finish a linked quest and grant its separate quest bonus. Removing or correcting sessions reconciles study rewards and study-completed quest progress in the same write. Boss linkage is part of Phase 5.

Study analytics includes date and subject filters, a focus chart, lifetime through daily views, per-subject and per-skill totals, streaks, session statistics, and weekly and monthly targets. Dates use a calendar picker. A full calendar heatmap remains future UI work.

## Earlier milestones

Phase 1 established the native iOS shell, offline persistence, basic platform integration and unsigned CI. Phase 2 added recurring and long-term quests. Phase 3 added skills, levels, experience, gold, streaks, optional health, rest periods and a reversible reward ledger.

## Build and tests

Phase 1 passed the GitHub Actions simulator workflow. Runs 2 through 4 failed to compile because of malformed source in quest reordering. The repair, commit 2858229, compiled the combined Phases 1–4 code and passed all 16 unit tests and 2 UI tests in [simulator run 5](https://github.com/solohoe/SoloQuest/actions/runs/46053889006). The run packaged the simulator app and uploaded the build artifact.

## Storage and deployment

Schema 4 migrates earlier files in place on the next successful write. The original prototype timer deadline is not converted into a rewardable study session because it has no recorded session metadata. Current builds are unsigned. Physical-device testing and TestFlight remain later milestones.
