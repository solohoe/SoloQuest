# Data model

Schema v1 contains the user-entered character name, an onboarding marker, a survival preference, a small wins counter and an optional absolute focus deadline. Schema v2 adds the quest book. Loading v1 supplies an empty book and the next successful write persists v2 under the same lock. Unknown schemas fail closed.

The book holds quest definitions, schedule revisions, occurrence records and append-only status events. Daily occurrence keys pair a quest UUID with the local Gregorian year, month and day. Deadlines use the same civil date convention. Changing time zones changes which day is current and leaves earlier records keyed as stored. Missed daily dates need no generated records. Schedule revisions allow reconstruction, apply immediately on the edit day, and retain earlier dates. Monthly and yearly quests each retain one progress record when an unfinished deadline is moved.

Completing a child stores the parent and contribution at the moment of completion. Reopening removes that contribution. A dependent completed goal whose progress falls below target reopens in the same write. Parent choices move strictly toward longer periods, so contribution chains cannot cycle.

Schema v3 adds skills, progression settings, source-keyed reward grants, streak totals and per-day health settlements. Earlier schemas load with empty progression. Reconciliation creates grants for active pre-upgrade completions using their current quest settings. The first grant snapshots the amounts and allocation. A later reversal marks the grant inactive and re-completion reactivates it. Character XP, gold and skill XP are derived from active grants. Health is independent of XP and gold.

Schema v4 adds an optional active study timer, subjects, study settings, session history and derived quest credits. A focus timer persists completed running seconds, its latest start timestamp and its plan. Its deadline caps rewarded seconds. Phase transitions wait for user input. Each timed focus session uses the timer ID as a reward key. Manual corrections preserve the session's rate and allocation snapshots. Time is assigned to the local calendar day at session end. Full minutes pay study rewards. A duration quest can pay its own bonus when it changes to complete.

Schema v5 adds character appearance, inventory counts, equipment slots, immutable purchase receipts, achievements and boss definitions. The profile transaction updates game rewards and inventory together. Boss reward IDs come from boss UUIDs. Achievement IDs hold the first unlock and reward snapshot. Inventory stays owned after a reward reversal, and spent gold offsets future earnings if it exceeds active reward totals.

Schema v6 adds optional local notification preferences. Widgets and Live Activities derive their projections from the existing shared quest, character and timer data. Widget and Live Activity mutations use the same locked persistence path as the app.
