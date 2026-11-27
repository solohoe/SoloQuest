# Project status

## Phase 3 RPG progression

Implemented a customizable skill book with optional templates, per-quest skill distribution, independent character and skill XP, levels 1–99, gold, a persistent source-keyed reward ledger, streaks and optional health. Reopening quests reverses their active rewards and dependent bonuses. Re-completing restores the same historical grant. Standard quest, bonus, curve and health settings are editable.

Health settles each elapsed eligible day once, including days away. Rest periods suppress adjustments, all-excused days are neutral, and character progression stays intact at zero health. A configured quest health reward can revive a weakened character immediately, and a successful daily adjustment can revive the character on the next day. Food, potions, inventory and equipment are covered in Phase 5. Study XP and quest linkage are covered in Phase 4.

## Phase 2 quest management

Daily recurrence, weekday and interval schedules, monthly and yearly deadlines, editing, numeric and duration progress, milestones, parent goal contributions, pause, skip, excuse, reordering, carry-forward, reminders, and history are implemented. Current-day schedule edits apply immediately. Reminders are rebuilt from the next 48 occurrences on app open or quest changes. Physical iPhone delivery still needs verification.

## Build and tests

Phase 1 passed the GitHub Actions simulator workflow in 3 minutes 4 seconds. Phase 2 was pushed with quest and migration tests. Its simulator result has not been verified in this workspace. Phase 3 adds tests for immutable grant reuse, reward reversal, skill allocation, streaks, missed days, recovery and the level cap. Phase 3 simulator verification is pending.

## Storage and deployment

The file-locked store now migrates schema 1 and 2 to schema 3. Phase 2 completions are first credited at migration using the surviving quest settings. SQLite and economy debits remain future work before inventory purchases. Builds are unsigned. TestFlight and physical iPhone checks remain later milestones.
