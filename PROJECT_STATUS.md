# Project status

## Continue without moving, Everyday tasks, widget choices, wins and project lists

Continue tomorrow from a task's swipe or menu on today no longer moves it off today. The task stays on today, marked Continues tomorrow if unfinished, so you can keep working on it; when the day ends the rollover carries it to the next day with its progress, whatever its unfinished policy says. Finishing it or choosing Don't continue tomorrow cancels the request, and used requests are cleared at rollover. Continue tomorrow on an earlier day and the evening review's bulk Continue tomorrow still move straight away.

Home now lists one-time tasks under Today's tasks and repeating daily tasks in their own Everyday section with a done count. Both can be dragged or moved from the menu. Show on widgets, in a task's menu or the editor, chooses which tasks appear on the Home Screen and Lock Screen widgets: when any of the day's tasks is chosen, the widgets show only those, in your order, and otherwise they show every task. Chosen tasks show a small phone icon.

A Today's wins section on Home logs wins through the day with their time, removable with a swipe, and ends with an End the day link to the evening review, which now opens with the day's wins and marks tasks that will continue tomorrow.

Projects have a new List tab, the default for projects without scheduled tasks, for things to do someday such as prints to make next. Items are added from a field that stays ready for the next one, checked off, dragged into order, edited with notes, swiped away, and finished ones collapse under Show done with Clear done items. List items aren't scheduled and give no rewards, so a list can't be farmed for XP; Schedule as a task turns one into a one-time project task on a chosen day and checks it off. The old Checklist tab is now called Tasks.

Schema 34 adds optional carryRequests to the quest book, showOnWidgets to tasks, wins to daily plans and listItems to projects. Backups check each. DailyFlowTests adds 8 unit tests. [Simulator run 48385321002](https://github.com/solohoe/SoloQuest/actions/runs/48385321002) passed 140 unit tests and all 8 UI tests.

## Character art refinement: faces, hands, feet, 3D pets and bosses

The 3D character's face now has eyes with whites, dark irises and a glint, brows, a chin, ears when no hood or long hair covers them, and a mouth with corners. The face moves: eyes blink about every four seconds and close while resting, eyes look down while studying, the mouth smiles at idle, grins open on level up and grimaces with a frown during an attack. Hands have a palm, curled fingers and a thumb, all colored by gloves when worn. Shoes have a darker sole, a shape that narrows toward the ankle and a rounded toe cap, and boots add a cuff with a gold trim from rare tier up.

Pets and bosses are now 3D models generated in code like the character, replacing the pixel portraits everywhere they appear: Companions, pet details and the evolution list, the character's companion, boss battles, the boss editor and dungeons. Every pet stage has its own model. The Seedling Sprout grows from a seed with two leaves into the Leafling with leaf arms, the Bloomkin with a pink bloom and the bark-bodied Grove Warden with a mossy collar, canopy and glowing eyes. The Pocket Kit has an oversized head and ears, the Trail Fox gains a scarf, the Ember Fox a glowing ember tail and back, and the Aurora Fox pale fur, aurora stripes and orbiting sparkles. The moth line starts as the Glow Grub, a segmented crawler with a glowing tail, then hovers as the Lantern Moth, the silver Moonwing with feathered antennae and the Starlight Monarch with star-spotted wings. Tails wag, wings flap, leaves sway, and the grub crawls. The bosses are an armored Guardian with horns and a planted greatsword, a floating Wisp with a crystal heart, flame crown and orbiting shards, and a moss-covered stone Golem with glowing eyes and a chest rune. A defeated boss slumps or sinks with its lights out beside a treasure chest and coins. Large views can be turned with a drag, list thumbnails stay still to keep lists light, and Reduce Motion or the Character animations setting stops movement. No schema change. Widget character art was already redrawn in the widget redesign. Hand-made USDZ parts remain optional.

CreatureModelTests adds 4 unit tests, and the character screenshot UI test now also captures pet, boss and face galleries. [Simulator run 47773284392](https://github.com/solohoe/SoloQuest/actions/runs/47773284392) passed 132 unit tests and all 8 UI tests, and its gallery screenshots were reviewed. [Free iPhone Build run 47775045922](https://github.com/solohoe/SoloQuest/actions/runs/47775045922) produced both IPAs. Animation smoothness and drag-to-turn need checking on the iPhone.

## Keep until done and your own task order

A daily task can now keep until done. The toggle sits in the editor's main section, and the long-press menu on Home and Tasks turns it on or off. If the task isn't checked off, the day rollover moves the same occurrence to the next day with its progress, checked steps and study time, every day until you finish it, and it pays its reward once. It uses the existing Continue tomorrow policy, so turning it off when a project, life profile or the global default would carry the task saves an explicit Keep history and start fresh. Kept tasks show a pin, and once carried their row says how many days and since when. The If unfinished picker under More options still offers every policy.

Home's open tasks can be put in your own order by holding and dragging a row, or with Move to top, Move up and Move down in its long-press menu. The order is saved per task, so repeating tasks keep their place on later days. Tasks you haven't placed, such as new ones, follow below in the automatic order of timed tasks by time, then flagged tasks. A Your order menu in the section header switches back to automatic order. The widgets use the same order, and the Lock Screen tasks widget shows your top three when three or more are left, dropping its title line to fit. Next Task shows your first. Schema 33 adds the optional taskOrder to the quest book, and backups reject duplicate or unknown IDs in it. TaskOrderAndKeepUntilDoneTests adds 9 unit tests. [Simulator run 47765699485](https://github.com/solohoe/SoloQuest/actions/runs/47765699485) passed 128 unit tests and all 7 UI tests. Dragging rows and the three-row Lock Screen layout need checking on the iPhone.

## A home your character lives in

Character › Home now draws the home as a cutaway room instead of a grid of icons: a Trail Tent, Riverside Cabin, Meadow Cottage, Lantern Lodge and a new Hilltop Manor (6 × 4, level 40 and 9,000 gold), each with its own walls, floor, roof, windows and lights, set outside under a sky that follows the time of day. Every piece of furniture is drawn, and the character lives in the room: every 20 seconds they walk to a free tile next to fitting furniture and relax with a coffee by the sofa or fire, read at the desk or bookshelf, daydream by the aquarium or star map, stretch, wave or celebrate a finished day. Between 11 pm and 6 am they sleep in the bed under the quilt, or doze standing when there's no bed. Fires flicker, the clock shows the time, fish swim and the record player plays. Reduce Motion or the Character animations setting keeps them still. Arrange furniture shows the tile grid for placing, moving and storing pieces. Ten new pieces join the shop: Wooden Stool, Floor Cushions, Dining Table, Record Player, Grandfather Clock, Cozy Sofa, Kitchen Stove, Aquarium, and the level-gated Arcade Cabinet (20) and Upright Piano (25). The catalog and tier list grew without a schema change, collection milestones already earned stay earned, and HouseDesignTests renders every house by day and night. [Simulator run 47481198509](https://github.com/solohoe/SoloQuest/actions/runs/47481198509) passed 119 unit tests and all 7 UI tests.

## Widget redesign with a living character

First iPhone use showed the Lock Screen tasks and character widgets disagreeing (2/3 and 1/3), because iOS refreshes widgets separately, and the character widget's four lines clipping. Each widget now holds one idea, and only the tasks widgets show a task count.

The Lock Screen tasks widget lists the tasks you have left with a faceted 2D character on the right, drawn in the 3D model's style with your hairstyle and beard. Its pose changes through timeline entries every 15 minutes: sleeping from 11 pm to 6 am, stretching or waving in the morning, flexing or cheering within 15 minutes of a completion, celebrating or resting once the day is done, resting more after 8 pm, and otherwise waving, idling, thinking, reading or resting. The medium and large Home Screen tasks widgets show the same character in full color in a scene whose sky changes for morning, day, evening and night. The character widget shows a level ring, XP bar and health. Widget views moved to Shared, and WidgetDesignTests renders every widget size, every pose and each time of day for review. The rest pose now stands with a hand on the hip and a coffee mug instead of sitting cross-legged, which read poorly on the Lock Screen; [simulator run 46985169611](https://github.com/solohoe/SoloQuest/actions/runs/46985169611) passed 115 unit and 7 UI tests.

[Simulator run 70](https://github.com/solohoe/SoloQuest/actions/runs/46600265892) passed 115 unit tests and all 7 UI tests, and [Free iPhone Build](https://github.com/solohoe/SoloQuest/actions/runs/46600264403) produced both IPAs. The pose timing and the Lock Screen tint need checking on the iPhone.

## Delete tasks and see their skills

Tasks can be deleted by swiping left on Home and Tasks, including completed and Later tasks, from the long-press menu or from the bottom of task details, always with a confirmation. A deleted task leaves every list and stops repeating, but it moves to an archive so XP, gold, skill XP, past perfect days, dungeon progress and history stay. Links from other tasks, time blocks, upcoming plans and skill roadmaps are cleared. A goal that an unfinished boss battle or an active real-life reward depends on can't be deleted until that is changed. Schema 32 adds deletedTasks.

Task rows show a colored tag with the main skill's icon and name, plus a count when XP is split. The editor has a Skill picker beside Priority, with the percentage split still under More options. Task details list each skill and its share, and a skill's page links to its tasks with their share. [Simulator run 64](https://github.com/solohoe/SoloQuest/actions/runs/46372315897) passed 114 unit tests and all 7 UI tests, including a swipe-to-delete check.

## Full app audit

Audited the whole app. The build has no Swift compiler warnings. The source has no forced unwraps, try!, fatalError or forced casts, array lookups by index are guarded, no user-facing text still says quest apart from the deliberate old widget link, every screen type is reachable, and every place that groups tasks by type handles weekly goals. Workflow actions moved off the retiring Node 20 runtime.

Added a test-only sample profile, loaded with --ui-sample-data, that fills every feature with realistic data, and a UI test that opens each screen and checks the app keeps running. [Simulator run 56](https://github.com/solohoe/SoloQuest/actions/runs/46355974119) passed all 112 unit tests and every Character and Settings screen with that data. The productivity crawl stopped early because the test's back step tapped the wrong navigation button, which is fixed. Its 50 screenshots showed no crashes and correct content on Home, Tasks, Weekly, Monthly and Yearly views, Later, Plan your week, reviews, Companions, Home decorations, Equipment, Seasons, Dungeons, Bosses, Adventure world, Prestige, Collection log, Achievements, Records, Shop and every Settings screen.

Fixed during the audit: Home's date title stayed on yesterday after midnight, Up next started time goals with 25 minutes instead of the minutes left, vertical swipes on the 3D character rotated it instead of scrolling the Character tab, and numeric goals wrongly said "Finish its steps first". They now say "Log progress in details".

The repository was made public so Actions minutes are free again. The crawl then found more bugs, all fixed:

- The Tasks shortcuts Inbox, Calendar, Projects and Routines were plain links in one list row, so a tap opened all four stacked. They are now separate buttons with one navigation destination. Home's Up next "Other options" link moved to the section header for the same reason.
- Tapping an exam or Add exam or certification did nothing, because the editor sheet hung off a list section. The Study screen now presents it.
- Plain-style buttons only responded on drawn content. Exam rows, unselected calendar days, time blocks and empty decor slots are now tappable across their whole area.

[Simulator run 63](https://github.com/solohoe/SoloQuest/actions/runs/46368306256) passed all 112 unit tests and all 7 UI tests, including both full screen crawls with sample data. The crawl opens every Home, Tasks, More menu, Study, Skills, Character and Settings screen, task details, a project, the completed list and the exam editor.

## Daily time goals and the disappearing weekday task

Tasks can have a time goal from the main editor section, for example 60 minutes of study a day. The row shows a ring that fills as focus and study time is logged. Tapping it starts Focus Mode with a countdown for the remaining minutes, or reopens a session already running for that task. The existing duration measure records the time, so the task completes itself when the goal is reached. Time goals no longer open More options automatically.

A daily task repeating on weekdays was not scheduled on a weekend, so it vanished from Today and Tasks with no explanation. The Tasks tab now has a Later section for daily tasks that aren't due today, including future one-time tasks, with the date each is next due. The editor shows the next due date under the repeat setting and warns when a pattern has no upcoming days. [Simulator run 55](https://github.com/solohoe/SoloQuest/actions/runs/46354828455) passed 112 unit and 5 UI tests, and [Free iPhone Build run 11](https://github.com/solohoe/SoloQuest/actions/runs/46355316953) produced both IPAs.

## Consistency: exam countdowns, weekly planning and streak protection

Study adds exams and certifications with a date, a study goal in hours and an optional subject. Study from the day an exam is added counts toward it, and the card shows days left, hours done, the minutes per day needed to finish by exam day and whether you are ahead, on track or behind an even pace. Home's study section shows the next exam. Exams can be marked as taken with a swipe.

Plan your week opens from Tasks › More and from Home during the first three days of a week until the week is planned. It shows last week's completed tasks, study time, weekly goals and best active streak, lets you carry each unfinished weekly goal into this week with its progress or drop it as skipped, and adds this week's goals and key tasks with natural-language quick add.

Repeating habits earn a rest day for every seven completions, holding up to three. When a habit has a missed day in the last three days after a run of completions, its details offer to spend a rest day, which marks that day excused, so the streak continues and rewards stay consistent with existing excused-day rules. An optional evening streak reminder, off by default, alerts once for each habit with a streak of three days or more that isn't done yet. Schema 31 adds exams, the planned week, protected days and the reminder settings. [Simulator run 53](https://github.com/solohoe/SoloQuest/actions/runs/46171980850) passed 110 unit and 5 UI tests, and [Free iPhone Build run 10](https://github.com/solohoe/SoloQuest/actions/runs/46172397168) produced both IPAs. The streak reminder needs checking on the iPhone.

## Faster access: Siri, Shortcuts, Control Center, Today widget and Up next

Siri and the Shortcuts app gain Start Study Session with minutes and mode, Start or Pause Focus, Complete Task, which names any open task or current goal, and What's Left Today, which reads the done count, the next task and today's study time. Quick capture remains. Study actions run inside the app, so they work without shared storage and start or update the Lock Screen Live Activity. Sessions reuse the latest subject and skill split. Every action reads the same store as the app, which is shared storage when available or the app's own folder otherwise.

A Control Center and Lock Screen control starts a 25-minute session or pauses, resumes or advances the current one. A Today widget for the Home Screen shows done and total, today's study time, the nearest goal or project deadline within two weeks and the next open tasks with checkmarks. Private projects stay hidden from Siri suggestions and widgets.

Home adds an Up next card with the priority engine's best daily task, the reasons it was chosen, a Start focus button that starts the timer and opens Focus Mode, and a link to other options. It hides while a session runs and can be turned off in Settings. [Simulator run 51](https://github.com/solohoe/SoloQuest/actions/runs/46169867925) passed 107 unit and 5 UI tests, wrote App Intents metadata for the app and widget extension, and its screenshots show Up next, the task time switch and the new setting. [Free iPhone Build run 9](https://github.com/solohoe/SoloQuest/actions/runs/46170373780) produced both IPAs. Siri phrases, the control and widgets need checking on the iPhone.

## Automatic backups, task times, smarter quick add and habit streaks

Automatic backups run when SoloQuest opens, every week by default or every day, and keep the newest five dated files. They are written to the app's Documents folder, which Files shows under On My iPhone › SoloQuest › Backups, and optionally to a folder you choose, such as one in iCloud Drive, through a saved security-scoped bookmark. That copy survives deleting the app. Failures are noted on the Backup screen without interrupting anything, and pruning removes only SoloQuest backup files.

Daily tasks can have a time of day. Turning a time on sets a matching reminder, which follows later time changes unless it was set separately. Home lists timed tasks first in time order, and rows show the time. Quick add on Home and Tasks, and inbox scheduling, now read times such as 6pm, 7:30pm, at 9 and noon, repeats such as every Monday, weekdays, weekly and monthly, days such as tomorrow and on Friday, priorities such as !high, !! and !low, durations such as for 2 hours, and #tags that match a project or become the category.

Repeating daily tasks show a streak badge once it reaches two days. Their details add a Consistency section with the current and best streak, the last 30 days' completion rate and a 12-week heatmap. Excused days are neutral and an open today never breaks a streak. Schema 30 adds only the optional task time. [Simulator run 49](https://github.com/solohoe/SoloQuest/actions/runs/46133888970) passed 104 unit and 5 UI tests after correcting a streak test that passed an unsaved task, and [Free iPhone Build run 8](https://github.com/solohoe/SoloQuest/actions/runs/46134273823) produced both IPAs. Folder backups, Files visibility and time reminders still need checking on the iPhone.

## iPhone feedback: weekly goals, widgets, Lock Screen and skills

Added weekly goals as a fourth task type with a default deadline at the end of the current week, a default reward of 150 XP and 30 gold that can be changed in Progression settings, carry to next week, a weekly goal option in capture, and linking so daily tasks count toward weekly goals and weekly goals count toward monthly and yearly ones. Home shows this week's goals with one-tap completion. Upcoming deadlines no longer repeat them.

Widgets showed no tasks on the free install because the unsigned build carried no App Group entitlement, so the widgets could not read the app's data. The free workflow now produces SoloQuest-widgets.ipa, ad-hoc signed with the App Group entitlement, beside SoloQuest-basic.ipa. Both plists declare ALTAppGroups, and the app and widgets read the group identifier from it so sideloading tools that rename the group still match. When shared storage becomes available, the app moves a profile saved in its own storage into the group the first time it launches, keeps a renamed copy, and never overwrites an existing shared profile. Whether a free Apple ID receives the App Group depends on the sideloading tool and still needs checking on the iPhone. The checklist widget now also fits the Lock Screen, with checkmarks for the next two open tasks.

Skills now start with eight starter skills when a profile has none. This runs once per profile, so deleted starter skills never return. Each skill row shows its level, a progress bar and the XP left until the next level. Schema 29 adds the weekly task type, an optional weekly reward and the starter skill marker. [Simulator run 47](https://github.com/solohoe/SoloQuest/actions/runs/46131632645) passed 100 unit and 5 UI tests, and its screenshots show the weekly type and starter skills with progress bars. [Free iPhone Build run 7](https://github.com/solohoe/SoloQuest/actions/runs/46131651811) produced both IPAs, and its log confirms the App Group entitlement on the app and widget in SoloQuest-widgets.ipa.

## Productivity-first redesign, priority 4

Added end-to-end UI tests for quick add on Home, closing the keyboard, one-tap completion, collapsing completed tasks, starting study from Home and stopping it in Study, creating a task in the editor, Settings, Character and Skills. Each step captures a screenshot that CI exports. Reviewing those screenshots found and fixed three problems: the quick add keyboard covered the tab bar with no way to close it, the Tasks shortcut row hid Routines off screen, and the reward note drew on top of the tab bar. Quick add now has a Close keyboard button, scrolling or submitting an empty entry closes the keyboard, the shortcuts use a two by two grid, and the reward note now appears as a small pill at the top of the screen, because the system tab bar drew over it at the bottom. An upgrade test saves a populated profile in the schema 18 format, loads it with the current app and confirms tasks, records, sessions, appearance, dungeon runs, active grants, XP, gold, achievements and records match, then saves and backs it up. Widget refresh, Lock Screen, Live Activity and Dynamic Island behavior still require checking on the iPhone, and touch rotation and 3D rendering performance need a device check. [Simulator run 45](https://github.com/solohoe/SoloQuest/actions/runs/46128754509) passed 96 unit and 5 UI tests, its screenshots confirmed each fix, and [Free iPhone Build run 6](https://github.com/solohoe/SoloQuest/actions/runs/46129507352) produced an installable IPA.

## Productivity-first redesign, priority 3, first pass

The pixel-art character was replaced with an original low-poly 3D character rendered with RealityKit, chosen over SceneKit because it is Apple's current 3D framework and integrates with SwiftUI. Every part is generated in code as faceted, flat-shaded geometry with human proportions, so no external 3D tools were needed. A joint hierarchy drives procedural idle, walk, attack, level-up, study and rest animations. Drag sideways or use the VoiceOver adjustable action to turn the character. Animations stop with Reduce Motion or the Character animations setting. The 3D view renders only in the Character tab, Appearance, Equipment and gear details. Home now shows a small level badge instead of the character, so productivity screens load no 3D scene.

Appearance adds olive and ebony skin, grey and white hair, Ponytail and Bald hairstyles, and moustache, goatee and full beard. Every equipment slot changes the model, including full helms with visors and plumes, coifs, hoods, wizard hats, crowns and wide hats, breastplates with pauldrons, leather jerkins, robes, greaves, chaps, robe skirts, gloves, vambraces, boots, capes, kite and round shields, swords, bows and staffs. Higher rarities add trims, ridges and plumes. Pets appear beside the character and grow with their stage.

Added 47 original shop items in three lines. Melee goes from Copper through Iron, Steel, Moonsilver and Emberforged to Starmetal. Ranged covers Leather, Hardleather and Wyrmhide, and Magic covers Apprentice, Adept and Arcanist. Each tier requires a lifetime level. Earned collection milestones now stay paid when the catalog grows. A gallery launch argument and screenshot UI test let CI capture renders, which the workflow exports as an artifact and prints into the log. Schema 28 adds only optional facial hair. [Simulator run 41](https://github.com/solohoe/SoloQuest/actions/runs/46126895958) passed 95 unit and 3 UI tests, two rounds of CI screenshots were reviewed to refine the model, and [Free iPhone Build run 4](https://github.com/solohoe/SoloQuest/actions/runs/46126916581) produced an installable IPA. Rendering performance and touch rotation still need checking on the iPhone.

Known limitations: faces, hands and feet are simpler than hand-made models, and widgets plus boss and pet portraits still use pixel art. Hand-made USDZ models can replace parts later. See ASSET_LICENSES.md.

## Productivity-first redesign, priority 2

The task editor now opens with the title focused and shows only the essentials: title, notes, type, date or repeat pattern, reminder, priority, life profile, project and steps. Repeat lists common patterns first. Difficulty, XP and gold, health, skill split, measurement, goal linking, category, icon, unfinished handling, planning flags, pause and private notes sit behind More options, whose summary shows what the task earns. More options opens automatically when an existing task already uses them. New tasks, including quick adds on Home and Tasks, reuse the difficulty and skill split of the last new task, skipping archived skills and invalid splits.

Study opens with today's and this week's totals and weekly goal progress, then a new session card with Timer, Stopwatch and Pomodoro, one-tap 15 to 90 minute durations, custom time, a subject menu and a large start button. It remembers the last timed session's mode, duration, subject and skill split. A running session shows a large clock with Pause or Resume and Stop. Subject weekly goals, history, analytics, manual logs and settings follow. Focus Mode no longer shows the character, skills or reward amounts, and its timer is larger. Settings adds a completion haptic and a switch that stops character and pet animations. Character and achievement notifications remain off by default, and the app plays no sounds. [Simulator run 36](https://github.com/solohoe/SoloQuest/actions/runs/46124369120) passed 90 unit and 2 UI tests, and [Free iPhone Build run 3](https://github.com/solohoe/SoloQuest/actions/runs/46124607241) produced an installable IPA. Testing on the iPhone is pending.

## Productivity-first redesign, priority 1

After first iPhone testing, SoloQuest became productivity first and RPG second. PRODUCT_VISION.md and ROADMAP.md describe the direction. User-facing text now says tasks instead of quests across screens, widgets, notifications, the App Intent and errors, while internal identifiers, widget kinds and stored data are unchanged. Tabs are Home, Tasks, Study, Skills and Character. Links to the old quests tab still open Tasks.

Home is a new Today screen with the date as its title, a profile menu, settings and a new task button. Below are the done and remaining counts with a progress bar and XP earned today, then today's checklist with one-tap completion circles, priority flags, swipe actions for continuing tomorrow, rescheduling and repeating, a quick add field that understands words like “tomorrow”, and collapsible completed tasks. Next come one-tap 25-minute, 50-minute and stopwatch starts with recent subjects, a running timer with pause and resume, today's study total, upcoming and overdue deadlines for goals, projects and milestones, morning and evening planning links, and a one-line character summary that opens Character. Every section except the checklist can be hidden in Settings.

Tasks uses the same checklist rows with an inline quick add, collapsible completed tasks, shortcut buttons for Inbox, Calendar, Projects and Routines, and a More menu for planning and organizing tools. New tasks default to one time unless a life profile sets another default. App settings moved from Character into a Settings sheet on Home. Character now groups its own summaries and features into Character, Adventure and Progress sections. A brief note above the tab bar shows XP and gold after a task or study change, and Settings can turn it off. [Simulator run 35](https://github.com/solohoe/SoloQuest/actions/runs/46123656543) passed 90 unit and 2 UI tests, including the updated task creation and tab navigation flows, and [Free iPhone Build run 2](https://github.com/solohoe/SoloQuest/actions/runs/46123952464) produced an installable IPA. Testing on the iPhone is pending.

## Free iPhone install

Added a manual **Free iPhone Build** workflow that builds an unsigned iPhone IPA with the widget extension for sideloading with a free Apple ID, and Windows steps in DEPLOYMENT.md. Changed the app and widget identifiers to com.solohoe.soloquest and the App Group to group.com.solohoe.soloquest, because free and paid signing both require identifiers no other team owns. No device has stored data under the previous provisional group, and the backup format marker is unchanged. [Free iPhone Build run 1](https://github.com/solohoe/SoloQuest/actions/runs/46095499177) compiled the app and widget extension for iPhone hardware and uploaded a 3.5 MB IPA. [Simulator run 34](https://github.com/solohoe/SoloQuest/actions/runs/46095492050) passed with the new identifiers. Installing on the iPhone is the next step.

## Ecosystem and release, milestone 1

Added optional Calendar and Reminders sync with explicit ownership, all off by default. SoloQuest owns exported time blocks. Each occurrence in the sync window, 14 days by default, becomes an event in a SoloQuest calendar or a writable calendar you choose. Missing copies are recreated, edits made in Calendar are replaced and reported, removed blocks delete their future events, and past events are left alone. Blocks in private projects export as “Focus block” without notes. Calendar owns imported events, which appear read-only in the SoloQuest calendar day view. Reminders owns imported reminders while they wait in the Inbox, so completing, renaming or deleting them in Reminders updates the Inbox. Converting or removing one in SoloQuest transfers ownership, and the reminder can then be marked complete. iOS asks for full access only when a feature is switched on. Sync runs when the app becomes active or from Sync now. Removing all SoloQuest events from Calendar is available. Backups leave out imported events. Ownership decisions live in a tested planner, and the EventKit adapter only applies them. Schema 27 adds the sync settings, links and imported event snapshot. [Simulator run 33](https://github.com/solohoe/SoloQuest/actions/runs/46094566473) compiled the app and widgets, passed 90 unit and 2 UI tests, and uploaded the simulator artifact. EventKit access, event creation and reminder completion need verification on a provisioned iPhone.

## Long-term progression, milestone 4

Added an optional seasonal catalog. Seasons follow the device date, with spring from March to May, summer from June to August, autumn from September to November and winter from December to February, shifted six months for the Southern Hemisphere setting. Each season sells three cosmetics for gold while it is active and offers a challenge of 40 completed tasks and 300 timed focus minutes within the season, which awards a keepsake, 400 XP and 150 gold. Challenge grants derive from history and are keyed by hemisphere, season and starting year, so reopening work deactivates them. Items return every year and stay owned. Turning the catalog off hides the Seasons screen and the Home banner without removing anything earned. Seasons are under Character. Schema 26 adds only the season settings. [Simulator run 32](https://github.com/solohoe/SoloQuest/actions/runs/46093828593) compiled the app and widgets, passed 86 unit and 2 UI tests, and uploaded the simulator artifact.

This completes the long-term progression phase. Ecosystem and release is next in ROADMAP.md.

## Long-term progression, milestone 3

Added optional prestige. At character level 30 in the current cycle, you can begin a new cycle at level 1 and gain a permanent rank: Bronze, Silver, Gold, Platinum, then Starlit. The first five ranks award a laurel or the Starlit Mantle. Character level is now split. The cycle level comes from lifetime XP minus the XP banked at the latest prestige, and drives the displayed level, XP bar, rank title, widgets and dungeon scaling. The lifetime level comes from all XP and keeps gating gear, decorations, home tiers, character classes and real-life rewards, so prestige never removes access. Prestige appends a history entry and never changes the reward ledger, gold, items, skills, achievements, records or the collection log. Today's latest prestige can be undone. Fresh Start and the hidden Starlit achievement track rank. Prestige is under Character. Schema 25 adds only the prestige history. [Simulator run 31](https://github.com/solohoe/SoloQuest/actions/runs/46093168650) compiled the app and widgets, passed 83 unit and 2 UI tests, and uploaded the simulator artifact.

## Long-term progression, milestone 2

Added a collection log covering gear, keepsakes, every pet stage, decorations, world regions and built-in achievements, with counts per category, recently found items, hints for missing entries and hidden achievements kept secret. Each entry records when it was first found, using the achievement unlock date, region arrival day, pet stage day or purchase receipt when available. The log is permanent, so a later reversal of the underlying progress keeps its history. Collection rewards at 25, 50, 75 and 100 percent are keyed by threshold and pay once. Skill capes are excluded so the total doesn't change when skills are added. The log is under Character. Schema 24 adds only the first-found dates. [Simulator run 30](https://github.com/solohoe/SoloQuest/actions/runs/46092428934) compiled the app and widgets, passed 81 unit and 2 UI tests, and uploaded the simulator artifact.

## Long-term progression, milestone 1

Added housing. Your home starts as a 3 × 3 Trail Tent and upgrades to a Riverside Cabin, Meadow Cottage and Lantern Lodge with character level requirements and gold. Fourteen decorations range from shop pieces to items earned through achievements, world regions and level. You place them on the room grid, with two-tile pieces needing both tiles, and can move or store them. Comfort is a cosmetic total of the home tier and placed pieces, and the Cozy Home achievement unlocks at 30. Decoration and upgrade purchases use the existing shop receipts, so gold accounting and owed gold match the shop. Earned pieces stay owned. Nothing expires or requires upkeep. The home is under Character. Schema 23 adds only the home tier and placements. [Simulator run 29](https://github.com/solohoe/SoloQuest/actions/runs/46091007394) compiled the app and widgets, passed 79 unit and 2 UI tests, and uploaded the simulator artifact.

## RPG engagement, milestone 6

Added evolving pets. The Seedling Sprout joins the Pocket Fox and Lantern Moth and is earned with the first completed quest. Each species has four stages with original pixel art. Only the active companion gains bond: 10 per completed task and 1 per timed focus minute, up to 60 a day. Manual logs don't count. Bond derives from history and a companion log written when a pet is chosen or sent to rest, so reopening a task removes its bond and the evolution grant for stages 2 to 4 follows. A pet that was equipped before this version starts its log on the next reconciliation. The pet grows on the character portrait, Companions under Character shows bond progress and each stage, and Home shows bond until the next evolution. First Evolution and Best Friends track the highest stage. Schema 22 adds only the companion log. [Simulator run 28](https://github.com/solohoe/SoloQuest/actions/runs/46090260611) compiled the app and widgets, passed 77 unit and 2 UI tests, and uploaded the simulator artifact.

This completes the RPG engagement phase. Long-term progression is next in ROADMAP.md.

## RPG engagement, milestone 5

Added an adventure world with seven regions from Willow Meadow to Starfall Summit. After you begin a journey, each completed task adds 10 steps, timed focus adds 1 step per minute up to 60 a day, and each perfect day adds 20. Manual logs and progress from before the journey don't count. Later regions also require a dungeon victory, a skill level or a best streak, and the road waits at a gate until it is met. Arrival grants are keyed by region, so reopening work deactivates them and replay reactivates the same grant. Keepsakes and two region backgrounds stay in the inventory once found. The map, next-destination progress, travel log and region details are under Character, and Home shows the next destination. Wayfarer and the hidden World Walker achievement track regions reached. Schema 21 adds only the journey start. [Simulator run 27](https://github.com/solohoe/SoloQuest/actions/runs/46089274879) compiled the app and widgets, passed 75 unit and 2 UI tests, and uploaded the simulator artifact.

## RPG engagement, milestone 4

Added personal records for most tasks in a day, most focus in a day and in a week, longest focus session, most XP in a day, best streak and fastest weekly dungeon. Records derive entirely from completed records, timed sessions, the active reward ledger and dungeon runs, so reopening a task or correcting a session updates them. Manual time logs are excluded. Each record keeps its improvement timeline, previous best and the date it was set. Home highlights unseen records, Evening Review lists records set that day, and the Records screen marks new bests before acknowledging them. Schema 20 adds only the acknowledged values. [Simulator run 26](https://github.com/solohoe/SoloQuest/actions/runs/46088237515) compiled the app and widgets, passed 72 unit and 2 UI tests, and uploaded the simulator artifact.

## RPG engagement, milestone 3

Added real-life rewards that you define and earn with gold, character level, current streak, completed tasks, timed focus minutes, dungeon victories or a selected quest. Counted requirements only include progress after the reward was created or last claimed, and they follow quest reversals. Rewards support one-time or repeatable claims, daily or weekly cooldowns, life-profile scope and archiving. Each claim is an immutable receipt with a snapshotted title and price. Undo returns the gold and keeps the receipt marked as undone. Claimed gold uses the same spent and owed accounting as shop purchases, so a later reward reversal shows as owed gold rather than deleting the claim. Home shows rewards that are ready, and the Earned It achievement unlocks with the first claim. Schema 19 is additive. [Simulator run 25](https://github.com/solohoe/SoloQuest/actions/runs/46086859341) compiled the app and widgets, passed 69 unit and 2 UI tests, and uploaded the simulator artifact.

## RPG engagement, milestone 2

Added optional daily and weekly dungeons with floors, task and focus damage, configurable rules, reversible win rewards, and a first-clear collectible. Entering a dungeon locks its task roster and rules. Manual focus logs do not deal damage. Dungeons are separate from long-term bosses. [Simulator run 24](https://github.com/solohoe/SoloQuest/actions/runs/46083250531) compiled the app and widgets, passed 64 unit and 2 UI tests, and uploaded the simulator artifact.

Complete the remaining development milestones before asking the user to test on iPhone or seek approval to distribute a TestFlight build.

## RPG engagement, milestone 1

Added per-skill learning roadmaps with specializations, milestones, certifications, practical exercises, prerequisite relationships, related tasks and projects, web resources, and optional XP and gold. Confirmation is explicit. Linked task completion does not validate a real-world credential. Milestone grants are source-keyed and reversible, and prerequisite loops are rejected. [Simulator run 23](https://github.com/solohoe/SoloQuest/actions/runs/46082340322) compiled the app and widgets, passed 62 unit and 2 UI tests, and uploaded the simulator artifact.



## Advanced productivity, milestone 5

Added weekly, monthly, and yearly reviews with elapsed-period comparisons, completion charts, focus breakdowns by profile, project and skill, earned rewards, missed and upcoming deadlines, and local CSV export. Added local search across tasks, projects, routines, the inbox and skills, with reusable filters. [Simulator run 22](https://github.com/solohoe/SoloQuest/actions/runs/46074674068) compiled the app and widgets, passed 59 unit and 2 UI tests, and uploaded the artifact. The first run caught a missing project-deadline helper, now resolved.



## Advanced productivity, milestone 4

Added explainable task recommendations using task and project priority, deadlines, pinned priorities, prerequisites, time estimates, chosen energy and profile scope. The Eisenhower view supports manual urgency and importance overrides. Numeric long-term goals show daily and weekly pace, recent progress and a projected completion date when data supports it. Forecasts use observed changes, linked completions and duration credits. Legacy manual progress remains in the overall total. [Simulator run 20](https://github.com/solohoe/SoloQuest/actions/runs/46073456332) compiled the app and widgets, passed 56 unit and 2 UI tests, and uploaded the simulator artifact.



## Advanced productivity, milestone 3

Added task-linked countdown, stopwatch and Pomodoro timers, plus a dedicated Focus Mode with subtasks, session notes, task switching and continue-later controls. A timer can track any task, and timed tasks receive duration credit for the selected occurrence. Project and profile attribution are saved with sessions, and study analytics separates study from task focus. Focus and study share one active timer and reward ledger. [Simulator run 19](https://github.com/solohoe/SoloQuest/actions/runs/46072479708) compiled the app and widgets, passed 53 unit and 2 UI tests, and uploaded the simulator artifact.

Live Activities include task context unless the project is private. Physical Lock Screen and Dynamic Island verification remains pending.

## Advanced productivity, milestone 2

Added Day, Week, Month and Agenda calendar views, local time blocks, repeating blocks, task and project links, profile colors, deadlines, an unscheduled-task list and a project calendar. Drag a task onto a calendar date or use its scheduling button, then confirm the block. Morning Briefing accounts for overlapping blocks in the work window and Evening Review includes tomorrow’s time blocks. [Simulator run 18](https://github.com/solohoe/SoloQuest/actions/runs/46071138543) compiled the app and widgets, passed 51 unit and 2 UI tests, and uploaded the simulator artifact.

Time blocks use local clock time and can end at midnight. Recurring edits apply to the series. Calendar import, export and synchronization are tracked in the ecosystem milestone.

## Advanced productivity, milestone 1

Added Projects with profile assignment, task lists, prerequisites, milestones, custom board columns, pinning, status, priority, planned time and linked focus totals. Drag or use the Move to column menu on cards. Dependencies gate completion across in-app, study and widget entry points, and cycles are rejected. Projects can be created from the Inbox. Private projects hide tasks from widgets and suppress task names in reminders and study Live Activity details. [Simulator run 17](https://github.com/solohoe/SoloQuest/actions/runs/46070048293) built the app and widgets, passed 48 unit and 2 UI tests, and uploaded the simulator artifact.

Calendar, time blocks, attachment management, recurring project templates and task-specific focus improvements are subsequent work.

## Productivity expansion, milestone 5

Added Morning Briefing and Evening Review to Home, with up to three daily priorities per profile, workload and deadline summaries, routine shortcuts, daily rewards and study totals, bulk unfinished-task decisions, next-day previews, and optional reflections. Moved work remains visible in review history. Projects, scheduled time blocks, dungeons, and personal record summaries can be included as those features arrive. [Simulator run 16](https://github.com/solohoe/SoloQuest/actions/runs/46069175440) built the app and widgets, passed 45 unit and 2 UI tests, and uploaded the artifact. The first run exposed a Swift type-check timeout in the quest error handler, resolved on the verified retry.

## Productivity expansion, milestone 4

Added quick capture and a local inbox, scheduling suggestions with a confirmation preview, conversion to tasks, goals, reminders, templates and notes, and a capture action for Siri and Shortcuts. Added life profiles with shared RPG progression, scope switching, customizable workdays and hours, and recurrence and unfinished-task defaults. Profiles group quests, goals, routines, inbox entries and skills. Project assignment and profile-specific notifications and analytics wait for their underlying systems. Signed Siri and device behavior still need iPhone verification. [Simulator run 14](https://github.com/solohoe/SoloQuest/actions/runs/46067711400) built the app and widgets, passed 42 unit and 2 UI tests, and uploaded the simulator artifact. The run generated App Intents metadata and reported a nonfatal error archiving shortcut phrase-training artifacts. Siri phrase activation remains unverified.

## Productivity expansion, milestone 3

Added task templates, editable routines, one-tap routine application, automatic routine repeats, pausing and archiving. Copy a day or week with a selectable preview and save a selection as a reusable routine. Copies retain configuration and start without progress. Existing series on destination dates are reused. [Simulator run 13](https://github.com/solohoe/SoloQuest/actions/runs/46066810037) compiled the app and widgets, passed 39 unit and 2 UI tests, and uploaded the simulator build.

Routine dependencies, time blocks and profile assignment require their underlying project, calendar and profile features.

## Productivity expansion, milestone 2

Continue and Reschedule move a daily task occurrence while keeping its ID, saved progress, checked subtasks, and recorded study time. A move can occupy an untouched destination occurrence and cannot overwrite saved work. The original date remains in the history and reward eligibility calculations. Repeat remains the action for a fresh occurrence.

Global unfinished-task defaults and per-task overrides support continuing, skipping, excusing, or starting fresh after a day rolls over. The shared store applies one decision per task per reconciliation day. This keeps a single outstanding carry when several days pass. Profile, project, and category policies and evening review decisions depend on later productivity milestones. [Simulator run 12](https://github.com/solohoe/SoloQuest/actions/runs/46065832216) compiled the app and widgets, passed all 36 unit and 2 UI tests, and uploaded the simulator build. The previous run passed its unit tests and failed the quest editor UI smoke test while acquiring keyboard focus.

## Productivity expansion, milestone 1

Added civil-date recurrence for one-time tasks, weekdays and weekends, weeks and months, quarters and years, alternating workweeks and month-position rules. Added end dates, explicit date exceptions, future schedule viewing and duplicate-safe repeat actions. Schema 7 preserves earlier recurrence revisions and quest progress. [Simulator run 10](https://github.com/solohoe/SoloQuest/actions/runs/46062172414) compiled the app and widgets, passed 32 unit and 2 UI tests, and uploaded the simulator build.

History-dependent recurrence, holiday sources, routine templates, profiles and the remaining priorities are tracked in ROADMAP.md.

## Phase 7 personal beta preparation

Added validated local backup export and restore, a confirmation before replacement, and permanent on-device deletion. Backups preserve saved data and omit in-progress timers. Added an app icon based on the supplied shield design, privacy manifests, file protection, and accessibility-size layouts for quest navigation and inventory. VoiceOver and physical-device verification are pending.

Added a manual GitHub Actions workflow for an App Store-signed archive and optional internal TestFlight upload. Both jobs have independent authorization gates. Signing credentials have not been configured and signed builds have not run. See DEPLOYMENT.md for Windows setup and the steps that require user approval.

## Verification

Phase 6 passed 24 unit tests and 2 UI tests in [simulator run 8](https://github.com/solohoe/SoloQuest/actions/runs/46059614278). [Phase 7 simulator run 9](https://github.com/solohoe/SoloQuest/actions/runs/46061113863) compiled the app and widget extension, passed 27 unit and 2 UI tests, and uploaded the simulator build. Windows checks also passed for app icon metadata, privacy manifest syntax, and synthetic provisioning profile validation. Backup tests cover saved-data round trips, invalid and future backups, legacy data, and deletion. iPhone verification, signing and distribution are still pending.

## Scope and deployment

SoloQuest remains offline by default. The system Files picker can export a backup to a location you choose. Automatic iCloud and CloudKit synchronization remain optional future work. Public App Store release remains a separate milestone requiring explicit authorization.
