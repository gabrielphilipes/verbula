import Testing
@testable import Study

@Suite("ReminderSwitch: the permission of the daily reminder (S5, criteria 35, 36, 42, AD-120)")
struct ReminderSwitchTests {
    @Test func turningOnAsksOnlyWhenTheSystemHasNotDecided() {
        #expect(ReminderSwitch.turnOn(permission: .notDetermined) == .requestPermission)
        #expect(ReminderSwitch.turnOn(permission: .allowed) == .on)
        #expect(ReminderSwitch.turnOn(permission: .denied) == .denied)
    }

    @Test func theAnswerDecidesTheSwitch() {
        #expect(ReminderSwitch.afterRequest(granted: true, stillWanted: true))
        #expect(!ReminderSwitch.afterRequest(granted: false, stillWanted: true))
    }

    @Test func turnedOffWhileAskingStaysOff() {
        #expect(!ReminderSwitch.afterRequest(granted: true, stillWanted: false))
        #expect(!ReminderSwitch.afterRequest(granted: false, stillWanted: false))
    }

    @Test func schedulesOnlyWhenOnAndAllowed() {
        #expect(ReminderSwitch.schedules(isOn: true, permission: .allowed))
        #expect(!ReminderSwitch.schedules(isOn: true, permission: .notDetermined))
        #expect(!ReminderSwitch.schedules(isOn: true, permission: .denied))
        #expect(!ReminderSwitch.schedules(isOn: false, permission: .allowed))
    }

    @Test func deniedLaterTurnsTheSwitchOff() {
        #expect(ReminderSwitch.turnsOff(isOn: true, permission: .denied))
        #expect(!ReminderSwitch.turnsOff(isOn: true, permission: .allowed))
        #expect(!ReminderSwitch.turnsOff(isOn: true, permission: .notDetermined))
        #expect(!ReminderSwitch.turnsOff(isOn: false, permission: .denied))
    }

    @Test func deniedLineFollowsThePermission() {
        #expect(ReminderSwitch.showsDeniedLine(permission: .denied))
        #expect(!ReminderSwitch.showsDeniedLine(permission: .allowed))
        #expect(!ReminderSwitch.showsDeniedLine(permission: .notDetermined))
    }

    @Test func onboardingStoresTheSwitchOnlyWhenConcluded() {
        #expect(ReminderSwitch.onboardingEnded(concluded: true, switchOn: true) == true)
        #expect(ReminderSwitch.onboardingEnded(concluded: true, switchOn: false) == false)
        #expect(ReminderSwitch.onboardingEnded(concluded: false, switchOn: true) == nil)
        #expect(ReminderSwitch.onboardingEnded(concluded: false, switchOn: false) == nil)
    }
}

@Suite("ReminderRuns: reschedules in series, the last wins (criterion 39, H3)")
struct ReminderRunsTests {
    /// Applies `steps` ("r" request, "f" finish) and returns what each call answered.
    static func run(_ steps: String) -> (answers: [Bool], runs: ReminderRuns) {
        var runs = ReminderRuns()
        let answers = steps.map { $0 == "r" ? runs.request() : runs.finish() }
        return (answers, runs)
    }

    @Test func firstRequestStartsARun() {
        let started = Self.run("r")
        #expect(started.answers == [true])
        #expect(started.runs.isRunning)
        let ended = Self.run("rf")
        #expect(ended.answers == [true, false])
        #expect(!ended.runs.isRunning)
    }

    @Test func requestsDuringARunWaitAndCoalesceIntoOneMoreRun() {
        let waiting = Self.run("rrr")
        #expect(waiting.answers == [true, false, false])
        #expect(waiting.runs.hasPending)
        // The first run ends: exactly one more run, reading the state of that moment.
        let rerun = Self.run("rrrf")
        #expect(rerun.answers.last == true)
        #expect(rerun.runs.isRunning)
        #expect(!rerun.runs.hasPending)
        let done = Self.run("rrrff")
        #expect(done.answers.last == false)
        #expect(!done.runs.isRunning)
    }

    @Test func aRequestDuringTheRerunRunsAgainAfterIt() {
        #expect(Self.run("rrfrff").answers == [true, false, true, false, true, false])
    }

    @Test func afterAllRunsEndARequestStartsAgain() {
        #expect(Self.run("rfr").answers == [true, false, true])
    }
}
