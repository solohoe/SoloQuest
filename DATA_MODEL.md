# Data model

Schema v1 contains the user-entered character name, an onboarding marker, a survival preference, a small wins counter and an optional focus deadline. The deadline is an absolute timestamp. An unknown schema fails closed and preserves the file. There are no older persisted versions to migrate yet.

Future storage will persist stable profile, skill, quest, schedule revision, occurrence, completion, progress, reward and session identifiers. Quest edits will affect future occurrences through versioned schedules. Daily occurrences will use a local calendar day and a persisted time-zone policy. Reward reversal will reconcile against the original source and amount rather than re-evaluating edited settings. Historical records and economy validation are acceptance criteria before enabling configurable reward operations.
