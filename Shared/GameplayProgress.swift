import Foundation

struct AchievementStats {
    var completed = 0
    var minutes = 0
    var sessions = 0
    var streak = 0
    var highest = 0
    var lowest = 0
    var victories = 0
    var yearly = 0
    var recoveries = 0
    var claims = 0
    var regions = 0
    var petStage = 0
    var comfort = 0
    var prestige = 0

    func value(_ metric: AchievementMetric) -> Int {
        switch metric {
        case .quests: completed
        case .focusMinutes: minutes
        case .sessions: sessions
        case .streak: streak
        case .skillLevel: highest
        case .allSkills: lowest
        case .boss: victories
        case .yearly: yearly
        case .revival: recoveries
        case .realRewards: claims
        case .regions: regions
        case .petStage: petStage
        case .comfort: comfort
        case .prestige: prestige
        }
    }
}

extension Profile {
    var goldOwed: Int { max(0, game.spent - progression.gold) }
    var availableGold: Int { max(0, progression.gold - game.spent) }

    var achievementStats: AchievementStats {
        let completed = questBook.records.filter { $0.status == .complete }
        let yearly = questBook.quests.filter { $0.period == .yearly }
        let activeSkillLevels = progression.skills.filter { !$0.archived }.map {
            LevelCurve.level(for: progression.xp(for: $0.id), scale: progression.settings.curveScale)
        }
        let studySessions = study.sessions.filter { $0.taskFocus == nil }
        return AchievementStats(completed: completed.count,
                                minutes: studySessions.reduce(0) { $0 + $1.seconds } / 60,
                                sessions: studySessions.count, streak: progression.bestStreak,
                                highest: activeSkillLevels.max() ?? 0, lowest: activeSkillLevels.min() ?? 0,
                                victories: game.bosses.filter { game.progress($0, quests: questBook, study: study).won }.count,
                                yearly: !yearly.isEmpty && yearly.allSatisfy { quest in
                                    completed.contains { $0.questID == quest.id }
                                } ? 1 : 0,
                                recoveries: game.recoveries,
                                claims: realRewards.redemptions.filter(\.active).count,
                                regions: game.world == nil ? 0 : max(0, worldProgress().reachedCount - 1),
                                petStage: petProgress().map(\.stage).max() ?? 0,
                                comfort: home.comfort, prestige: prestigeRank)
    }

    mutating func reconcileGame(now: Date = .now) {
        questBook.syncStudy(study.sessions, now: now)
        if questBook.handleUnfinished(at: now) {
            questBook.syncStudy(study.sessions, now: now)
        }
        progression.reconcile(questBook, study: study, now: now)
        progression.reconcileLearningRewards()
        reconcileDungeonRewards()
        reconcileWorldRewards()
        reconcilePetRewards(now: now)
        reconcileSeasonalRewards()
        for boss in game.bosses where game.progress(boss, quests: questBook, study: study).won {
            progression.putGameGrant(id: "boss-" + boss.id.uuidString, title: boss.name,
                                     reward: boss.prize, day: QuestDay(now))
        }
        if survivalEnabled {
            let currentHealth = progression.health
            if game.lastHealth == 0 && currentHealth > 0 { game.recoveries += 1 }
            game.lastHealth = currentHealth
        }
        let stats = achievementStats
        for rule in game.achievements {
            if game.unlocked[rule.id] == nil && stats.value(rule.metric) >= rule.target {
                game.unlocked[rule.id] = AchievementUnlock(date: now, reward: rule.reward)
            }
            if let earned = game.unlocked[rule.id], earned.reward.xp > 0 || earned.reward.gold > 0 {
                progression.putGameGrant(id: "achievement-" + rule.id, title: rule.name,
                                         reward: earned.reward, day: QuestDay(earned.date))
            }
        }
        let level = LevelCurve.level(for: progression.xp, scale: progression.settings.curveScale)
        for item in Gear.all(skills: progression.skills) where game.inventory[item.id] == nil {
            guard let unlock = item.unlock else { continue }
            let earned: Bool
            switch unlock {
            case .level(let needed): earned = level >= needed
            case .quests(let needed): earned = stats.completed >= needed
            case .boss: earned = stats.victories > 0
            case .achievement(let id): earned = game.unlocked[id] != nil
            case .skill(let id):
                earned = LevelCurve.level(for: progression.xp(for: id), scale: progression.settings.curveScale) == 99
            }
            if earned { game.inventory[item.id] = 1 }
        }
        reconcileHomeUnlocks()
        reconcileCollectionLog(now: now)
    }

    mutating func useGear(_ item: Gear, now: Date = .now) throws {
        guard survivalEnabled, progression.health < 100 else { throw GameError.fullHealth }
        let healing = try game.consume(item)
        var supplies = progression.recoveryItems ?? [:]
        supplies[QuestDay(now), default: 0] += healing
        progression.recoveryItems = supplies
    }
}

extension Progression {
    mutating func putGameGrant(id: String, title: String, reward: Reward, day: QuestDay, skillXP: [UUID: Int] = [:]) {
        if let index = ledger.firstIndex(where: { $0.id == id }) {
            ledger[index].active = true
        } else {
            ledger.append(RewardGrant(id: id, title: title, day: day, reward: reward, skillXP: skillXP))
        }
    }
}
