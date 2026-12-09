# Testing

The macOS workflow runs hosted XCTest for default and reopened profiles, timer deadline behavior, concurrent store writes and future schema preservation. XCUITest checks skipping onboarding, navigation and starting and stopping a focus session.

Windows can check repository contents, configuration, scripts and archive integrity. Xcode generation, app compilation, XCTest and XCUITest run on macOS. App Group access, Lock Screen authentication, widget refresh, perceived timer accuracy, suspension and Dynamic Island require a provisioned iPhone to verify.

On device, add the Small Wins widget to both screens, record one win from each entry point and verify a single increment in the app. Start focus, lock and resume the phone, then verify the countdown remains accurate and stopping clears the activity. Repeat with Live Activities disabled. Test across fresh install and update before relying on the store.

Phase 3 extends XCTest coverage to immutable grant reuse, skill XP allocation, the level cap, streaks, health settlement, rest periods and revival. Verify the user-facing reward editor, skill book and progression settings during simulator review.
Phase 4 tests timer persistence, pause exclusion, Pomodoro phase transitions, linked duration accumulation and corrections. On iPhone, start a short countdown, lock the screen and verify the Live Activity and completion alert. Reopen and confirm that history shows the session once. Verify stopwatch recovery and test with alerts disabled.

Phase 6 simulator tests exercise the shared persistence operations used by App Intents. On a provisioned iPhone, add Character, Daily Progress and Next Quest to the Lock Screen, and Checklist to the Home Screen. Complete a ready quest from each surface, confirm rewards appear only once, then reopen the app. Check unscheduled dates, quiet hours and display after midnight. Run countdown, stopwatch and Pomodoro, pause and resume from the Lock Screen and Dynamic Island, and confirm the saved timer matches. Try while locked and after authentication. Dynamic Island requires a compatible model.

Phase 7 tests backup round trips, timer exclusion, invalid and future files, schema migration, and idempotent deletion. During iPhone verification, export to Files, create a second quest, restore the backup, and verify the restored history and widgets. Then verify data deletion with a throwaway profile. Check VoiceOver focus order, extra-large Dynamic Type, reduced motion, widget redaction while locked, and notification quiet hours. Use the separate manual archive gate to validate real provisioning.

The first expansion milestone tests leap days, month-end anchors, date exceptions, alternating workweeks, daylight saving boundaries, older revisions and duplicate-safe repeat.

Milestone 2 tests occurrence identity, subtask preservation, destination conflicts, moved study minutes, backup round trips and idempotent carry across multiple missed days.

Milestone 3 tests template reuse, fresh occurrence creation, week offsets, copy deduplication, routine pause history and backup round trips.

Milestone 4 tests capture parsing and conversion, profile filtering, work hours, backups, and shared progression. Install a signed build to verify Siri and Shortcuts capture.

Milestone 5 tests scoped priorities, reflection persistence, atomic bulk decisions and derived rewards after reversal.

Project tests cover dependency enforcement, cycle rejection, board movement, backup round trips, private widget projection and deduplicated focus totals.

Calendar tests cover local time across daylight saving, project filtering, linked blocks, deadline projection, backup and overlapping work capacity.

Task focus tests cover timer persistence, overlap prevention, pausing across dates, project and task attribution, private Live Activity context, and atomic work completion with duration credit.

Priority and forecast tests cover time and energy ranking, prerequisite handling, missing progress history, corrected amounts, and linked reward reversal.

Review and search tests cover equal elapsed comparisons, excused days, linked focus attribution, CSV text safety, accent-insensitive queries, and backup of saved filters.

Roadmap tests cover cycles, prerequisites, explicit confirmation, reward reversal and backup.

Dungeon tests check locked rosters, reversible rewards, time caps, manual-log exclusion and backups.

Real-life reward tests cover idempotent claims, weekly cooldowns, undo with receipt retention, insufficient gold, counted requirements after reversal and after each claim, one-time goal rewards, manual-log exclusion, owed gold after reward reversal, schema 18 loading and orphan receipt rejection in backups.

Personal record tests cover improvement timelines, reversal back to an earlier best, acknowledgement, records set on a day, manual-log exclusion, weekly totals, duration formatting, lower-is-better dungeon records, ledger XP and backups.

Adventure world tests cover the journey start boundary, idempotent start, arrival dates, region-keyed grants after reversal, retained keepsakes, manual-log exclusion, dungeon gates opening and blocking arrival, and backups.

Pet tests cover the starter unlock, companion-only bond, stage thresholds and names, evolution grant reversal, resting a pet, legacy companion backfill, the daily focus cap, manual-log exclusion, locked pets and backups.

Housing tests cover idempotent receipts, spent gold, placement bounds and overlap for two-tile pieces, owned-copy limits, comfort, storing pieces, locked and level-gated decorations, tier upgrades, earned decorations staying owned, backups and rejection of over-placed backups. HouseDesignTests checks that the character stands on free tiles next to fitting furniture, sleeps in the bed at night and still has a place in a full room, and renders every house by day and night with each activity. On iPhone, open Character › Home and watch the character move between activities and sleep in bed after 11 pm.

Collection log tests cover best-known dates from regions, achievements and receipts, permanence after reversal, excluded pets and consumables, unique entry IDs, single-payment completion milestones, ignored retired keys and backups.

Prestige tests cover the level requirement, idempotent prestige, cycle and lifetime levels, unchanged ledger XP, rank cosmetics, rank names, same-day undo, cycle-scaled dungeons, backups and rejection of decreasing prestige history.

Seasonal catalog tests cover northern and southern windows across the year boundary, idempotent and in-season purchases, owned and disabled states, challenge completion dates, manual-log exclusion, grant reversal with retained keepsakes and backups.

External sync tests cover owner-wins planning for exported events, recreated and deleted copies, untouched past events, replaced Calendar edits, private-project export, idempotent round trips, reminder import, external rename, completion and deletion, ownership transfer with optional completion, settings limits and backups without imported events.

Character model tests check that equipment changes the generated parts, helmets hide hair and facial hair where expected, bows hide shields, every motion poses without changing the model, generated gear IDs are unique and level gated, earned collection milestones survive catalog growth, and older appearances decode. The character gallery UI test captures screenshots that the simulator workflow exports. On a provisioned iPhone, turn on each feature and accept the permission prompt, then confirm time blocks appear in the chosen calendar. Edit one in Calendar and confirm the next sync restores it. Confirm events from another calendar appear in the day view. Add a reminder, confirm it reaches the Inbox, convert it and confirm it is completed in Reminders. Finally, remove SoloQuest events from Calendar.

Productivity flow UI tests cover quick add, closing the keyboard, one-tap completion, completed-task collapse, study from Home, the task editor, Settings, Character and Skills, and attach screenshots of each screen. The upgrade compatibility test loads a schema 18 profile and compares progress, rewards and records after reconciliation. The simulator workflow prints small JPEG previews of every screenshot into its log between SHOT-BEGIN and SHOT-END markers, so they can be reviewed without artifact downloads.

Weekly goal and skill tests cover week deadlines, linking rules, linked progress, default and older reward settings, backups, starter skills that are added once and never replace custom skills, and moving a local profile into shared storage without overwriting one already there. On the iPhone, install SoloQuest-widgets.ipa, add the Checklist widget to the Home Screen and Lock Screen, and confirm tasks appear and the checkmark completes one after unlocking.

Productivity extras tests cover quick add parsing of times, repeats, days, priorities, durations and tags, project matching, time reminders, backups of task times, streaks with excused days and an open today, consistency statistics, backup scheduling, dated backup files and pruning that leaves other files alone. On the iPhone, choose a backup folder in iCloud Drive, tap Back up now and confirm the file appears in Files.

Quick action tests cover reused study setups, refusing to replace a running session, the start, pause and resume cycle of the focus control, and Today widget study time and deadlines. On the iPhone, say "Start studying in SoloQuest", "Complete" followed by a task name, and "What's left today in SoloQuest". Add the Focus control in Control Center and the Today widget to the Home Screen, then use each once.

Consistency tests cover exam pace by subject, daily minutes needed, ahead, behind and reached states, exam validation and backups, weekly plan detection, carrying and dropping last week's goals, rest days earned from completions, protecting a missed day to restore a streak, the rest day limit and refusing protection before any completion.

Time goal and schedule tests cover weekday tasks on a weekend moving to Later with Monday as the next date, future one-time tasks, the editor preview for unsaved repeat settings, patterns without upcoming days, and a time-goal task that completes once focus time reaches its goal.

The screen crawl UI test launches with --ui-testing --ui-sample-data, opens every screen in Home, Tasks, the More menu, Study, Skills, Character and Settings, checks the app is still running after each tap and attaches a screenshot of each. The simulator workflow prints SHOT-NAME lines that map exported screenshot files to these names.

Task deletion tests cover kept XP and skill XP, unchanged past perfect days, a deleted task no longer blocking today's perfect day, cleared prerequisites and time block links, boss goal protection and backup round trips. The screen crawl swipes to delete a task and confirms it disappears. On iPhone, delete a task with earned XP and confirm the level and skill XP don't drop.

WidgetDesignTests renders every widget family from the sample profile, each character pose and the Home Screen tasks widget at four times of day, and attaches review sheets that the workflow prints as screenshots. On iPhone, add the Lock Screen and Home Screen tasks widgets, confirm the pose changes over an hour, that completing a task makes the character flex or cheer, and that the tasks and character widgets never show different task counts.

Keep until done and task order tests cover carrying an unfinished occurrence across several days with one reward, kept progress, the toggle against inherited policies, tasks without the setting staying put, automatic order, drag and menu moves, ranked tasks staying ahead of new ones, reordering a partial list, widget order and backups that reject duplicate or unknown IDs. On the iPhone, drag a task on Home, check the Lock Screen tasks widget shows the top three in that order, and leave a kept task unfinished overnight.

Creature model tests check the character's face, hand and foot parts, gloves replacing bare hands, helmets hiding ears, a distinct model for every pet stage, defeated bosses with treasure, and that animation keeps every model intact, pets above the ground and bosses within size. The screenshot UI test also captures the pet, boss and face galleries for review. On the iPhone, open Character › Companions and a boss, turn each model and check animation is smooth.

Daily flow tests cover Continue tomorrow staying on today and carrying with progress at rollover, finished and cancelled requests not moving, requests overriding a skip policy, which tasks count as everyday, widgets showing only chosen tasks in your order, wins per day through backup, project list add, check off, reorder, rename, schedule and remove, and backups rejecting broken lists, wins and requests. On the iPhone, continue a task and check it stays on today, choose a task to show on widgets, log a win and open End the day, and add items to a project list.
