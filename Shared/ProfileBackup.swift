import Foundation

enum BackupError: LocalizedError {
    case tooLarge, invalidFile, unsupportedFormat, unsupportedProfile, invalidData
    var errorDescription: String? {
        switch self {
        case .tooLarge: "This backup is larger than 32 MB."
        case .invalidFile: "Choose a SoloQuest backup file."
        case .unsupportedFormat, .unsupportedProfile: "This backup needs a newer version of SoloQuest."
        case .invalidData: "The backup contains invalid or inconsistent data."
        }
    }
}

struct ProfileBackup: Codable {
    static let maximumBytes = 32 * 1024 * 1024
    private static let marker = "com.soloquest.backup"
    private static let formatVersion = 1

    let format: String
    let version: Int
    let exported: Date
    let profile: Profile

    static func encode(_ original: Profile, at date: Date = .now) throws -> Data {
        var profile = original
        profile.study.active = nil
        profile.focusEnd = nil
        profile.questBook.externalSync?.events = []
        let backup = Self(format: marker, version: formatVersion, exported: date, profile: profile)
        let data = try JSONEncoder().encode(backup)
        guard data.count <= maximumBytes else { throw BackupError.tooLarge }
        return data
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes else { throw BackupError.tooLarge }
        struct Header: Decodable {
            let format: String
            let version: Int
            let profile: ProfileHeader
            struct ProfileHeader: Decodable { let version: Int }
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.format == marker else {
            throw BackupError.invalidFile
        }
        guard header.version == formatVersion else { throw BackupError.unsupportedFormat }
        guard (1...Profile.currentVersion).contains(header.profile.version) else { throw BackupError.unsupportedProfile }
        guard let backup = try? decoder.decode(Self.self, from: data) else { throw BackupError.invalidData }
        var profile = backup.profile
        profile.study.active = nil
        profile.focusEnd = nil
        try validate(profile)
        return Self(format: marker, version: formatVersion, exported: backup.exported, profile: profile)
    }

    private static func validate(_ profile: Profile) throws {
        try check(profile.smallWins >= 0)
        try check(profile.characterName.count <= 60)
        let book = profile.questBook
        try check(unique(book.everyTask.map(\.id)))
        try check(unique(book.records.map(\.id)))
        try check(unique(book.events.map(\.id)))
        try check(unique(book.records.map {
            $0.questID.uuidString + "/" + ($0.occurrence?.widgetKey ?? "goal")
        }))
        let questIDs = Set(book.everyTask.map(\.id))
        let recordsByID = Dictionary(uniqueKeysWithValues: book.records.map { ($0.id, $0) })
        try check(valid(book.unfinishedCheckedThrough))
        if let order = book.taskOrder {
            try check(order.count <= 10_000 && unique(order) && order.allSatisfy(questIDs.contains))
        }
        try check(unique(book.everyTask.flatMap { ($0.occurrenceMoves ?? []).map(\.id) }))
        for quest in book.everyTask {
            try check(valid(quest.start) && valid(quest.deadline))
            try check(valid(quest.recurrenceOptions))
            var latestByRecord: [UUID: QuestDay] = [:]
            for move in quest.occurrenceMoves ?? [] {
                try check(valid(move.from) && valid(move.to) && move.from != move.to)
                try check(recordsByID[move.recordID]?.questID == quest.id)
                if let previous = latestByRecord[move.recordID] { try check(previous == move.from) }
                latestByRecord[move.recordID] = move.to
            }
            for (id, day) in latestByRecord { try check(recordsByID[id]?.occurrence == day) }
            try check(unique(quest.subtasks.map(\.id)))
            try check(!quest.target.isNaN && (0...1_000_000_000_000).contains(quest.target))
            try check(!quest.parentCredit.isNaN && (0...1_000_000_000_000).contains(quest.parentCredit))
            try check((0...400_000).contains(quest.customXP ?? 0) && (0...400_000).contains(quest.customGold ?? 0))
            try check((0...100).contains(quest.healthReward ?? 0))
            try check((0..<1440).contains(quest.time ?? 0))
            try check(weightsAreValid(quest.skillWeights ?? [:]))
            if let parent = quest.parentID {
                try check(parent != quest.id && questIDs.contains(parent))
            }
            if let reminder = quest.reminder {
                try check((0..<24).contains(reminder.hour) && (0..<60).contains(reminder.minute))
            }
            try check(unique(quest.scheduleHistory.map(\.effective)))
            for schedule in quest.scheduleHistory {
                try check(valid(schedule.effective) && valid(schedule.start) && (1...365).contains(schedule.interval))
                try check(valid(schedule.options))
            }
        }
        for item in book.records + book.events {
            try check(questIDs.contains(item.questID) && valid(item.occurrence))
            try check(!item.amount.isNaN && (0...1_000_000_000_000).contains(item.amount))
            try check(!item.parentCredit.isNaN && (0...1_000_000_000_000).contains(item.parentCredit))
            if let parent = item.parentID {
                try check(parent != item.questID && questIDs.contains(parent))
            }
        }
        let workspace = book.lifeWorkspace
        try check(unique(workspace.profiles.map(\.id)) && unique(workspace.captures.map(\.id)))
        let profileIDs = Set(workspace.profiles.map(\.id))
        if let active = workspace.activeProfileID { try check(profileIDs.contains(active)) }
        for profile in workspace.profiles {
            try check(!profile.name.isEmpty && (0..<1440).contains(profile.opensAt)
                      && (1...1440).contains(profile.closesAt) && profile.opensAt < profile.closesAt)
            try check(!profile.workdays.isEmpty && profile.workdays.allSatisfy { (1...7).contains($0) })
        }
        for capture in workspace.captures {
            try check(!capture.text.isEmpty && capture.text.count <= 1_000)
            if let profile = capture.lifeProfileID { try check(profileIDs.contains(profile)) }
        }
        let projects = book.allProjects
        try check(unique(projects.map(\.id)))
        for project in projects {
            try check(!project.name.isEmpty && valid(project.start) && valid(project.deadline))
            try check(project.deadline.map { $0 >= project.start } ?? true)
            try check((0...1_000_000).contains(project.estimateMinutes))
            try check(!project.columns.isEmpty && unique(project.columns.map(\.id)))
            try check(unique(project.milestones.map(\.id)) && project.milestones.allSatisfy { valid($0.due) })
            if let scope = project.lifeProfileID { try check(profileIDs.contains(scope)) }
            let items = project.listItems ?? []
            try check(items.count <= 5_000 && unique(items.map(\.id)))
            try check(items.allSatisfy { !$0.title.isEmpty && $0.title.count <= 500 && $0.notes.count <= 8_000 &&
                $0.done == ($0.completed != nil) })
        }
        for quest in book.quests {
            do { try book.validateDependencies(quest) }
            catch { throw BackupError.invalidData }
            if let estimate = quest.estimatedMinutes { try check((0...1_000_000).contains(estimate)) }
        }
        try check(unique(book.timeBlocks.map(\.id)))
        for block in book.timeBlocks {
            try check(valid(block.day) && valid(block.ends))
            do { _ = try book.validatedBlock(block) }
            catch { throw BackupError.invalidData }
            if let scope = block.lifeProfileID { try check(profileIDs.contains(scope)) }
        }
        if let preferences = book.priorityPreferences { try check((0...480).contains(preferences.availableMinutes)) }
        for change in book.goalProgressChanges ?? [] {
            try check(questIDs.contains(change.questID) && valid(change.day))
            try check(!change.delta.isNaN && (-1_000_000_000_000...1_000_000_000_000).contains(change.delta))
        }
        try check(valid(book.plannedWeek) && (book.protectedDays?.count ?? 0) <= 10_000)
        if let sync = book.externalSync {
            try check((1...60).contains(sync.settings.horizonDays) && unique(sync.links.map(\.id)))
            try check(sync.links.count <= 20_000 && sync.events.count <= 2_000 && sync.notices.count <= 20)
            try check(sync.links.allSatisfy { !$0.externalID.isEmpty && valid($0.day) })
        }
        let searches = book.searchPresets ?? []
        try check(unique(searches.map(\.id)))
        for preset in searches {
            try check(!preset.title.isEmpty && preset.title.count <= 80)
            if let scope = preset.query.lifeProfileID { try check(profileIDs.contains(scope)) }
        }
        let plans = book.dailyPlans ?? []
        try check(unique(plans.map { $0.day.widgetKey + "/" + ($0.lifeProfileID?.uuidString ?? "all") }))
        for plan in plans {
            try check(valid(plan.day) && plan.reflection.count <= 8_000)
            try check(plan.priorities.count <= 3 && unique(plan.priorities))
            try check(plan.priorities.allSatisfy { questIDs.contains($0) })
            if let scope = plan.lifeProfileID { try check(profileIDs.contains(scope)) }
            let wins = plan.wins ?? []
            try check(wins.count <= 200 && unique(wins.map(\.id)))
            try check(wins.allSatisfy { !$0.text.isEmpty && $0.text.count <= 500 })
        }
        let carries = book.carryRequests ?? []
        try check(carries.count <= 10_000 && unique(carries.map { $0.questID.uuidString + "/" + $0.day.widgetKey }))
        try check(carries.allSatisfy { questIDs.contains($0.questID) && valid($0.day) })
        let library = book.planningLibrary
        try check(unique(library.templates.map(\.id)) && unique(library.routines.map(\.id)))
        let templateIDs = Set(library.templates.map(\.id))
        try check(unique(library.routines.flatMap { $0.entries.map(\.id) }))
        for routine in library.routines {
            try check(!routine.entries.isEmpty && routine.entries.allSatisfy {
                templateIDs.contains($0.templateID) && (0...6).contains($0.offset)
            })
        }
        for template in library.templates {
            try check(template.task.period == .daily && unique(template.task.subtasks.map(\.id)))
            try check(!template.task.target.isNaN && (0...1_000_000_000_000).contains(template.task.target))
            try check(weightsAreValid(template.task.skillWeights ?? [:]))
        }
        let periods = Dictionary(uniqueKeysWithValues: book.everyTask.map { ($0.id, $0.period) })
        for (source, target) in book.quests.map({ ($0.id, $0.parentID) }) + book.records.map({ ($0.questID, $0.parentID) }) {
            if let target {
                guard let child = periods[source], let parent = periods[target] else { throw BackupError.invalidData }
                try check(child.canCount(toward: parent))
            }
        }
        for credit in book.studyCredits ?? [] {
            try check(questIDs.contains(credit.questID) && valid(credit.day) && valid(credit.occurrence))
            try check((0...1_000_000_000).contains(credit.seconds))
        }
        try validateProgression(profile.progression)
        try validateStudy(profile.study)
        try validateGame(profile.game, questIDs: questIDs, profileIDs: profileIDs)
        let settings = profile.notificationPreferences
        try check([settings.quietStart, settings.quietEnd, settings.reviewMinute, settings.streakNudgeMinute ?? 0]
            .allSatisfy { (0..<1_440).contains($0) })
    }

    private static func validateProgression(_ progression: Progression) throws {
        try check(unique(progression.skills.map(\.id)))
        for skill in progression.skills {
            do { try Progression.validateRoadmap(skill.learningNodes) }
            catch { throw BackupError.invalidData }
            for node in skill.learningNodes {
                try check(!node.title.isEmpty && valid(node.reward))
                try check(node.resources.allSatisfy { LearningMilestone.resourceURL($0) != nil })
            }
        }
        try check(unique(progression.ledger.map(\.id)))
        try check(unique(progression.healthLog.map(\.day)))
        let settings = progression.settings
        try check((1...100).contains(settings.curveScale))
        try check(settings.healthAdjustments.count == 5 && settings.healthAdjustments.allSatisfy { (-100...100).contains($0) })
        for reward in [settings.daily, settings.weekly ?? RewardSettings.defaultWeekly, settings.monthly, settings.yearly,
                       settings.perfect, settings.seven, settings.thirty] {
            try check(valid(reward))
        }
        for grant in progression.ledger {
            try check(valid(grant.day) && valid(grant.reward) && (0...100).contains(grant.health))
            try check(grant.skillXP.values.allSatisfy { (0...10_000_000_000).contains($0) })
        }
        for entry in progression.healthLog {
            try check(valid(entry.day) && (-100...100).contains(entry.delta))
        }
        for (date, amount) in progression.recoveryItems ?? [:] {
            try check(valid(date) && (0...1_000_000_000).contains(amount))
        }
        try check(valid(progression.healthStart) && valid(progression.restThrough))
    }

    private static func validateStudy(_ study: StudyBook) throws {
        try check(unique(study.subjects.map(\.id)) && unique(study.examList.map(\.id)))
        for exam in study.examList {
            try check(!exam.name.isEmpty && exam.name.count <= 80 && valid(exam.date) && (1...1_000).contains(exam.targetHours))
        }
        try check(unique(study.sessions.map(\.id)))
        try check((0...100).contains(study.settings.xpPerMinute) && (1...120).contains(study.settings.goldInterval))
        for session in study.sessions {
            try check(valid(session.day) && (1...1_000_000_000).contains(session.seconds))
            try check((0...100).contains(session.xpPerMinute) && (1...120).contains(session.goldInterval))
            try check(weightsAreValid(session.weights))
            if let task = session.taskFocus { try check(valid(task.occurrence)) }
        }
    }

    private static func validateGame(_ game: Gameplay, questIDs: Set<UUID>, profileIDs: Set<UUID>) throws {
        if let home = game.home {
            try check(HomeTier.all.contains { $0.id == home.tier } && unique(home.placements.map(\.id)))
            let layout = home.layout
            var cells = Set<Int>()
            for placement in home.placements {
                let width = HomeDecor.find(placement.decorID)?.width ?? 1
                try check(!placement.decorID.isEmpty && placement.decorID.count <= 64)
                try check((0..<layout.rows).contains(placement.row) && placement.column >= 0 &&
                          placement.column + width <= layout.columns)
                for column in placement.column..<placement.column + width {
                    try check(cells.insert(placement.row * 100 + column).inserted)
                }
            }
            for (id, placed) in Dictionary(grouping: home.placements, by: \.decorID) {
                try check(placed.count <= game.inventory["decor-" + id, default: 0])
            }
        }
        let prestige = game.prestige ?? []
        try check(unique(prestige.map(\.id)) && prestige.allSatisfy { $0.xp >= 0 && (1...99).contains($0.level) })
        try check(zip(prestige, prestige.dropFirst()).allSatisfy { $0.xp <= $1.xp && $0.date <= $1.date })
        let collection = game.collectionLog ?? [:]
        try check(collection.count <= 10_000 && collection.keys.allSatisfy { !$0.isEmpty && $0.count <= 128 })
        let companions = game.companionLog ?? []
        try check(companions.count <= 100_000 && companions.allSatisfy { ($0.petID?.count ?? 1) <= 64 && $0.petID != "" })
        let seen = game.recordsSeen ?? [:]
        try check(seen.count <= 100 && seen.allSatisfy { !$0.key.isEmpty && $0.key.count <= 64 && (0...10_000_000_000).contains($0.value) })
        let shelf = game.realRewards ?? RealRewardShelf()
        try check(unique(shelf.rewards.map(\.id)) && unique(shelf.redemptions.map(\.id)))
        let rewardIDs = Set(shelf.rewards.map(\.id))
        for reward in shelf.rewards {
            try check(!reward.title.isEmpty && reward.title.count <= 80 && reward.detail.count <= 500)
            try check((0...100_000).contains(reward.cost) && (1...1_000_000).contains(reward.target))
            if reward.requirement == .goal { try check(reward.goalID.map(questIDs.contains) ?? false) }
            if let scope = reward.lifeProfileID { try check(profileIDs.contains(scope)) }
        }
        for claim in shelf.redemptions {
            try check(rewardIDs.contains(claim.rewardID) && valid(claim.day) && !claim.title.isEmpty)
            try check((0...100_000).contains(claim.cost))
        }
        let dungeons = game.dungeonRuns ?? []
        try check(unique(dungeons.map(\.id)))
        if let settings = game.dungeonSettings { try check(valid(settings)) }
        for run in dungeons {
            try check(run.id.hasPrefix("dungeon-") && valid(run.enteredOn) && valid(run.end) && run.end >= run.enteredOn)
            let expected = run.cadence == .daily ? 3 : 5
            try check(run.floorHealth.count == expected && run.floorHealth.allSatisfy { (10...100_000_000).contains($0) })
            try check(valid(run.rules) && valid(run.reward))
            try check(run.slots.allSatisfy { questIDs.contains($0.taskID) && valid($0.day) &&
                $0.day >= run.enteredOn && $0.day <= run.end })
        }
        try check(unique(game.purchases.map(\.id)))
        try check(unique(game.bosses.map(\.id)))
        try check(unique(game.achievements.map(\.id)))
        try check((0...1_000_000_000).contains(game.recoveries))
        for purchase in game.purchases { try check((0...100_000).contains(purchase.price)) }
        for count in game.inventory.values { try check((1...1_000_000).contains(count)) }
        for boss in game.bosses {
            try check((10...10_000).contains(boss.maximum))
            try check((0...100).contains(boss.questDamage) && (0...100).contains(boss.studyDamage))
            try check(valid(boss.deadline) && valid(boss.prize))
            if let goal = boss.goal { try check(questIDs.contains(goal)) }
        }
        for rule in game.achievements { try check(rule.target > 0 && valid(rule.reward)) }
        for unlock in game.unlocked.values { try check(valid(unlock.reward)) }
    }

    private static func weightsAreValid(_ values: [UUID: Int]) -> Bool {
        values.isEmpty || (values.count <= 100 && values.values.allSatisfy { (1...100).contains($0) } &&
                           values.values.reduce(0, +) == 100)
    }

    private static func valid(_ options: RecurrenceOptions?) -> Bool {
        guard let options else { return true }
        return valid(options.end) && options.excluded.allSatisfy { valid($0) } &&
            (1...7).contains(options.monthWeekday) && options.alternateWeekdays.allSatisfy { (1...7).contains($0) }
    }

    private static func valid(_ settings: DungeonSettings) -> Bool {
        (0...500).contains(settings.questDamage) && (0...500).contains(settings.perfectDayDamage) &&
            (0...20).contains(settings.focusDamagePerMinute) && (0...120).contains(settings.dailyFocusCap)
    }

    private static func valid(_ reward: Reward) -> Bool {
        (0...10_000_000_000).contains(reward.xp) && (0...10_000_000_000).contains(reward.gold)
    }

    private static func valid(_ day: QuestDay?) -> Bool {
        guard let day else { return true }
        guard (1900...2200).contains(day.year), (1...12).contains(day.month), (1...31).contains(day.day),
              let date = day.date() else { return false }
        return QuestDay(date) == day
    }

    private static func unique<T: Hashable>(_ values: [T]) -> Bool { Set(values).count == values.count }

    private static func check(_ condition: Bool) throws {
        guard condition else { throw BackupError.invalidData }
    }
}
