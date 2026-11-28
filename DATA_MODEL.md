# Data model

Schema v1 contains the user-entered character name, an onboarding marker, a survival preference, a small wins counter and an optional absolute focus deadline. Schema v2 adds the quest book. Loading v1 supplies an empty book and the next successful write persists v2 under the same lock. Unknown schemas fail closed.

The book holds quest definitions, schedule revisions, occurrence records and append-only status events. Daily occurrence keys pair a quest UUID with the local Gregorian year, month and day. Deadlines use the same civil date convention. Changing time zones changes which day is current and leaves earlier records keyed as stored. Missed daily dates need no generated records. Schedule revisions allow reconstruction, apply immediately on the edit day, and retain earlier dates. Monthly and yearly quests each retain one progress record when an unfinished deadline is moved.

Completing a child stores the parent and contribution at the moment of completion. Reopening removes that contribution. A dependent completed goal whose progress falls below target reopens in the same write. Parent choices move strictly toward longer periods, so contribution chains cannot cycle.

Schema v3 adds skills, progression settings, source-keyed reward grants, streak totals and per-day health settlements. Earlier schemas load with empty progression. Reconciliation creates grants for active pre-upgrade completions using their current quest settings. The first grant snapshots the amounts and allocation. A later reversal marks the grant inactive and re-completion reactivates it. Character XP, gold and skill XP are derived from active grants. Health is independent of XP and gold.

Schema v4 adds an optional active study timer, subjects, study settings, session history and derived quest credits. A focus timer persists completed running seconds, its latest start timestamp and its plan. Its deadline caps rewarded seconds. Phase transitions wait for user input. Each timed focus session uses the timer ID as a reward key. Manual corrections preserve the session's rate and allocation snapshots. Time is assigned to the local calendar day at session end. Full minutes pay study rewards. A duration quest can pay its own bonus when it changes to complete.

Schema v5 adds character appearance, inventory counts, equipment slots, immutable purchase receipts, achievements and boss definitions. The profile transaction updates game rewards and inventory together. Boss reward IDs come from boss UUIDs. Achievement IDs hold the first unlock and reward snapshot. Inventory stays owned after a reward reversal, and spent gold offsets future earnings if it exceeds active reward totals.

Schema v6 adds optional local notification preferences. Widgets and Live Activities derive their projections from the existing shared quest, character and timer data. Widget and Live Activity mutations use the same locked persistence path as the app.

The first expansion milestone extends schedule revisions with optional end dates, explicit excluded dates, and weekday-pattern settings. Older revisions decode with their original behavior. The recurrence resolver uses local Gregorian civil dates with no background generation. Repeat creates a distinct one-time definition linked to its source series; repeating onto an already scheduled date, or requesting the same repeat twice, leaves the existing occurrence in place. Schema 8 adds an optional occurrence-move history keyed by the same quest record UUID across dates. Each move keeps both dates and its reason. Study credit follows moved occurrences while study sessions retain their actual dates. Unfinished handling stores a civil-day reconciliation checkpoint and optional policy overrides.

Schema 9 adds optional planning-library records. Templates hold a frozen task configuration. Routines contain ordered template references and relative day offsets. Routine-generated series retain stable entry IDs, while day and week copies use the source series identity and target civil date to avoid duplicates. Backup restores the library with the rest of the quest book.

Schema 10 adds the optional life workspace, profile and inbox IDs, and profile references on tasks, routines, and skills. Existing records remain unassigned and visible in All profiles. Profile selection and work hours affect views, not reward eligibility. Inbox conversion creates the requested destination and removes the capture in a single profile write.

Schema 11 adds optional daily plans keyed by civil day and active life-profile scope. Plans hold up to three quest IDs and an optional reflection. Review totals derive from active reward grants and recorded study sessions. Bulk decisions commit atomically alongside the existing occurrence transitions.

Schema 12 adds optional project records and task project, board, prerequisite and estimate fields. Dependencies reference stable quest UUIDs in the same project. Weekly or one-time prerequisites use their latest recorded state on days without an occurrence. Existing completions remain recorded when a prerequisite is reopened. Project time totals derive from linked study sessions, each counted once per project.

Schema 13 adds optional local time block definitions with civil dates, start minutes, duration, recurrence, and task, project or profile links. Calendar views resolve blocks on demand and merge rows with task and milestone deadlines.

Schema 14 adds optional task-focus context to active timer plans and saved sessions. It captures the task, selected occurrence, project, profile and system-surface privacy at timer start. Session IDs and reward keys are unchanged. Task duration credit follows an occurrence when it is moved. A session keeps its actual elapsed time and completion date.

Schema 15 adds optional task priority and classification flags, recommendation preferences, and signed numeric changes for long-term goals. Forecast pace uses the most recent seven civil days and derives linked contributions from active completions and sessions.

Schema 16 adds optional named search filters. Periodic reviews derive metrics from existing schedule revisions, records, study sessions, and the active reward ledger. Scoped reward totals include identifiable quest and session grants. All-profiles totals include shared bonuses.

Schema 17 adds optional learning milestones to skills. Prerequisites reference milestone IDs in the same skill and form an acyclic graph. Confirmed milestones may activate a stable learning grant containing character XP, matching skill XP, and gold.

Schema 18 adds optional dungeon settings and run snapshots keyed by cadence and civil period. Damage derives from unique scheduled task slots and recorded timer sessions. The run key is also the victory grant key.

Schema 19 adds an optional real-life reward shelf to gameplay. Rewards hold a price, an optional requirement with a target or quest ID, a cooldown, a repeatable flag, an archive flag, an optional life profile and a creation date. Claims are receipts keyed by a caller-provided UUID with the reward ID, snapshotted title and price, timestamp and civil day. Undo sets a refund date and never removes the receipt. Active claim prices add to the gameplay spent total used for available and owed gold. Counted requirements derive from completed records, timed sessions and dungeon victories after the later of the creation date and the latest active claim. Rewards with claims are archived instead of deleted.

Schema 20 adds optional acknowledged personal record values keyed by record kind. Records themselves are not stored. They derive from completed records by completion day, timed sessions by session day and Monday-start week, active ledger XP by grant day, the derived best streak, and weekly dungeon victories. A record moves only on a strict improvement, so ties keep the earlier date.

Schema 21 adds an optional journey start date. Regions are a fixed catalog. Travel derives per civil day from completions after the start, capped timed focus and active perfect-day grants. A region is reached when cumulative distance, its gate and every earlier region are met, and its date is the day the distance was crossed. Arrival grants use region-keyed IDs. Keepsakes follow the existing rule that inventory stays owned after a reward reversal.

Schema 22 adds an optional companion log of pet IDs, or no pet, with the time each change took effect. Choosing or resting a pet appends an entry. A pet equipped before schema 22 receives one entry at its first reconciliation. Bond derives from completions and timed sessions attributed to the companion active at their timestamps, with focus capped per civil day. Stage dates are the days bond crossed each threshold, and evolution grants use pet and stage keyed IDs.

Schema 23 adds an optional home with a tier and grid placements. Decorations are a fixed catalog owned through inventory keys prefixed with decor-. Purchases of decorations and tiers append the existing purchase receipts, so they count toward spent gold. Placements reference catalog IDs, stay inside the tier grid, never overlap, and never exceed the owned count. Earned decorations follow the rule that inventory stays owned after a reward reversal.

Schema 24 adds an optional collection log mapping entry IDs to their first-found dates. IDs are prefixed with gear, decor, pet with species and stage, region or achievement. Reconciliation adds newly satisfied entries using the best known date and never removes one. Completion grants use threshold-keyed IDs and are dated by the entry that crossed each threshold. Log keys that no longer match the catalog are kept and ignored.

Schema 25 adds optional prestige entries with an ID, date, the lifetime XP at that moment and the cycle level reached. Entries must have non-decreasing XP and dates. Cycle XP is lifetime XP minus the latest entry's XP, floored at zero. The ledger is never modified, so reward reversal and replay behave as before. Unlock checks use the lifetime level. Display, widgets and dungeon scaling use the cycle level.

Schema 26 adds optional season settings with an enabled flag and a Southern Hemisphere flag. Season windows derive from civil dates. Challenge progress counts completions by completion day and timed sessions by session day inside a window. Grants use IDs containing the hemisphere, season and starting year. Seasonal purchases append the existing purchase receipts.

Schema 27 adds optional external sync state to the quest book: settings, links, an imported event snapshot, the last sync time and notices. Each link pairs a local key with an EventKit identifier, an owner, the fingerprint last written or seen, and the occurrence day for exported blocks. Exported block keys combine the block ID and civil day. Reminder links use the capture ID and are released when ownership transfers. Links for past exported events are pruned after 30 days. Backups keep settings and links and drop the imported event snapshot.

Schema 28 adds optional facial hair to the character appearance. Generated equipment lines are part of the fixed gear catalog and use the existing inventory, purchase receipts and equipment slots. Collection milestone grants already in the ledger stay active when the catalog grows.

Schema 29 adds the weekly task period, an optional weekly reward setting that falls back to 150 XP and 30 gold, and an optional starter skill marker. Weekly goals behave like monthly and yearly deadline goals, with one record per goal. Daily tasks can count toward weekly and monthly goals, weekly goals toward monthly and yearly goals, and any shorter goal toward yearly goals. Earlier profiles never contain weekly goals, so they decode unchanged.

Schema 30 adds an optional time of day to tasks, stored as minutes after midnight. Streaks derive from existing occurrence records and schedules. Automatic backup settings, the last backup date and the optional folder bookmark are device preferences outside the profile, so they are not part of backups.

Schema 31 adds optional study exams with a name, date, target hours, optional subject, creation time and taken flag. Exam progress derives from study sessions after creation, excluding task focus. The quest book adds the first day of the last planned week and protected habit days keyed by task and day. Rest days available derive from completed habit occurrences minus protected days. Protecting a day sets its record to excused. Notification preferences add optional streak reminder settings.
