import Foundation

/// A realistic profile for automated screen tests, loaded only with the --ui-sample-data launch argument.
/// It touches every feature so tests exercise screens with real content, not just empty states.
enum SampleData {
    static func profile(now: Date = .now) -> Profile {
        let calendar = QuestDay.calendar
        func date(_ offset: Int, _ hour: Int = 9) -> Date {
            let base = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
            return calendar.date(byAdding: .day, value: offset, to: base) ?? base
        }
        func day(_ offset: Int) -> QuestDay { QuestDay(date(offset)) }

        var profile = Profile()
        profile.characterName = "Rowan"
        profile.onboardingComplete = true
        profile.survivalEnabled = true
        profile.progression.healthStart = day(-14)
        profile.progression.addStarterSkills()
        let skills = Dictionary(uniqueKeysWithValues: profile.progression.skills.map { ($0.name, $0.id) })
        let start = day(-20)

        let work = LifeProfile(name: "Work")
        let personal = LifeProfile(name: "Personal")
        try? profile.questBook.saveLifeProfile(work)
        try? profile.questBook.saveLifeProfile(personal)

        var project = TaskProject(name: "Network+ certification")
        project.start = start
        project.deadline = day(10)
        project.status = .inProgress
        project.milestones = [ProjectMilestone(title: "Finish chapter 5", due: day(4))]
        try? profile.questBook.saveProject(project)

        var tasks: [Quest] = []
        func add(_ quest: Quest) {
            try? profile.questBook.save(quest, today: quest.start)
            tasks.append(quest)
        }
        var meditate = Quest(title: "Meditate", start: start)
        meditate.recurrence = .everyDay
        meditate.skillWeights = skills["Discipline"].map { [$0: 100] }
        add(meditate)
        var standup = Quest(title: "Team standup", start: start)
        standup.recurrence = .workdays
        standup.time = 9 * 60 + 30
        standup.lifeProfileID = work.id
        add(standup)
        var study = Quest(title: "Study networking", start: start)
        study.recurrence = .everyDay
        study.measure = .duration
        study.target = 60
        study.unit = "minutes"
        study.projectID = project.id
        add(study)
        var gym = Quest(title: "Gym", start: start)
        gym.recurrence = .weekdays
        gym.weekdays = [2, 4, 6]
        gym.time = 18 * 60
        gym.priorityLevel = .high
        gym.priority = true
        add(gym)
        var pack = Quest(title: "Pack for the trip", start: day(0))
        pack.recurrence = .once
        pack.measure = .subtasks
        pack.subtasks = [QuestSubtask(title: "Clothes"), QuestSubtask(title: "Chargers"), QuestSubtask(title: "Tickets")]
        add(pack)
        var dentist = Quest(title: "Dentist appointment", start: day(3))
        dentist.recurrence = .once
        add(dentist)

        let weekEnd = QuestPeriod.weekly.defaultDeadline(from: now)
        var run = Quest(title: "Run 15 km", start: day(-6))
        run.period = .weekly
        run.measure = .number
        run.target = 15
        run.unit = "km"
        run.deadline = weekEnd
        add(run)
        var garage = Quest(title: "Clean the garage", start: day(-12))
        garage.period = .weekly
        garage.deadline = QuestBook.weekStart(of: day(0)).date().flatMap { calendar.date(byAdding: .day, value: -1, to: $0) }.map { QuestDay($0) }
        add(garage)
        var save = Quest(title: "Save 500 dollars", start: day(-15))
        save.period = .monthly
        save.measure = .financial
        save.target = 500
        save.unit = "$"
        save.deadline = QuestPeriod.monthly.defaultDeadline(from: now)
        add(save)
        var books = Quest(title: "Read 24 books", start: day(-60))
        books.period = .yearly
        books.measure = .number
        books.target = 24
        books.deadline = QuestPeriod.yearly.defaultDeadline(from: now)
        add(books)

        for offset in -14 ... -1 {
            let saved = profile.questBook.quests
            for task in saved where task.period == .daily && task.recurrence != .once {
                guard task.isScheduled(on: day(offset)) else { continue }
                if task.id == meditate.id && offset == -6 { continue }
                if task.id == meditate.id && offset == -3 {
                    try? profile.questBook.setStatus(.excused, for: task.id, at: date(offset, 20))
                    continue
                }
                if task.id == gym.id && offset.isMultiple(of: 4) { continue }
                if task.id != study.id { try? profile.questBook.setStatus(.complete, for: task.id, at: date(offset, 20)) }
            }
        }
        try? profile.questBook.setStatus(.complete, for: meditate.id, at: date(0, 7))
        try? profile.questBook.setAmount(6, for: run.id, at: date(0, 8))
        try? profile.questBook.setAmount(320, for: save.id, at: date(0, 8))

        let network = StudySubject(name: "Network+", weeklyMinutes: 300)
        let python = StudySubject(name: "Python")
        profile.study.subjects = [network, python]
        for offset in -10 ... -1 {
            var plan = StudyPlan()
            plan.mode = offset.isMultiple(of: 2) ? .stopwatch : .countdown
            plan.minutes = 45
            plan.subjectID = offset.isMultiple(of: 3) ? python.id : network.id
            plan.weights = skills["Knowledge"].map { [$0: 100] } ?? [:]
            plan.quests = offset.isMultiple(of: 3) ? [] : [study.id]
            let begin = date(offset, 19)
            guard (try? profile.study.start(plan, at: begin)) != nil else { continue }
            profile.study.act(.stop, at: begin.addingTimeInterval(Double(30 + (offset + 10) * 4) * 60))
        }
        try? profile.study.log(plan: StudyPlan(), minutes: 25, ended: date(-2, 21), now: now)
        var exam = StudyExam(name: "Network+", date: day(25), targetHours: 40, subjectID: network.id)
        exam.created = date(-12)
        try? profile.study.saveExam(exam, today: day(-12))

        try? profile.questBook.capture("Call the bank tomorrow", at: date(0, 8))
        try? profile.questBook.capture("Idea: weekly review checklist", at: date(0, 8))
        _ = try? profile.questBook.saveTemplate(for: meditate.id)
        try? profile.questBook.saveBlock(TimeBlock(title: "Deep work", day: day(0), startMinute: 10 * 60, minutes: 90,
                                                   recurrence: .workdays))

        profile.beginJourney(now: date(-14))
        profile.reconcileGame(now: now)

        if let sprout = Gear.catalog.first(where: { $0.id == "sprout" }), profile.game.inventory["sprout"] != nil {
            try? profile.game.equip(sprout, now: date(-13))
        }
        for id in ["copper-sword", "copper-helm", "leather-jerkin"] {
            if let item = Gear.catalog.first(where: { $0.id == id }) {
                try? profile.buyGear(item, id: UUID(), now: date(-1))
                try? profile.game.equip(item, now: date(-1))
            }
        }
        try? profile.buyDecor("fern", receipt: UUID(), now: date(-1))
        try? profile.placeDecor("fern", column: 0, row: 0)
        try? profile.saveRealReward(RealReward(title: "Movie night", cost: 100, cooldown: .weekly))
        profile.enterDungeon(.weekly, now: now)
        var boss = Boss(name: "Certification Guardian")
        boss.goal = save.id
        boss.deadline = day(20)
        boss.started = date(-5)
        try? profile.game.saveBoss(boss, quests: profile.questBook)
        profile.reconcileGame(now: now)
        return profile
    }
}
