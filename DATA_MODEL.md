# Data model

Schema v1 contains the user-entered character name, an onboarding marker, a survival preference, a small wins counter and an optional absolute focus deadline. Schema v2 adds the quest book. Loading v1 supplies an empty book and the next successful write persists v2 under the same lock. Unknown schemas fail closed.

The book holds quest definitions, schedule revisions, occurrence records and append-only status events. Daily occurrence keys pair a quest UUID with the local Gregorian year, month and day. Deadlines use the same civil date convention. Changing time zones changes which day is current and leaves earlier records keyed as stored. Missed daily dates need no generated records. Schedule revisions allow reconstruction, apply immediately on the edit day, and retain earlier dates. Monthly and yearly quests each retain one progress record when an unfinished deadline is moved.

Completing a child stores the parent and contribution at the moment of completion. Reopening removes that contribution. A dependent completed goal whose progress falls below target reopens in the same write. Parent choices move strictly toward longer periods, so contribution chains cannot cycle.

Schema v3 adds skills, progression settings, source-keyed reward grants, streak totals and per-day health settlements. Earlier schemas load with empty progression. Reconciliation creates grants for active pre-upgrade completions using their current quest settings. The first grant snapshots the amounts and allocation. A later reversal marks the grant inactive and re-completion reactivates it. Character XP, gold and skill XP are derived from active grants. Health is independent of XP and gold.
