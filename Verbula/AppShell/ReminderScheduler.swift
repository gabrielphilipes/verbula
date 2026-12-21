import AppKit
import Foundation
import Observation
import os
import Study
import UserNotifications

/// Phase 3a S5: the daily review reminder (criteria 34–42, door 5, AD-120, AD-123).
///
/// Reschedules on app launch (`start`), local midnight and wake (`ReviewCenter.now`), every queue
/// change (`Vocabulary.revision`), the active language, and the A1/A4 settings (`settingsRevision`):
/// removes every pending request with the `review-reminder-` prefix and adds the ones of
/// `ReminderPlan` for the active language. Reschedules run one at a time and the last one wins
/// (`ReminderRuns`, H3); each run reads the state when it starts.
///
/// Only turning a reminder switch on (A1, or O5 when the onboarding is concluded) asks for the
/// notification permission (criterion 35); denied, the switch goes back off and A1 shows the denied
/// line (criterion 36, `ReminderSwitch`).
///
/// Also the `UNUserNotificationCenter` delegate: a reminder shows as a banner while Verbula is in
/// front, and clicking it calls `onOpenReview` (criterion 41).
@MainActor @Observable
final class ReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    /// The system's notification permission as last read (never asked by reading it).
    private(set) var permission: NotificationPermission = .notDetermined
    /// The switch was turned on and the system is answering; the switch shows on meanwhile.
    private(set) var isTurningOn = false
    /// The author's latest intent on the switch. A permission answer is applied only while it is on, so
    /// turning the switch off while the system prompt is up wins over a later "Allow" (L2).
    private(set) var wantsOn = false

    /// Opens the main window on Review (criterion 41). Set by `AppShell`.
    @ObservationIgnored var onOpenReview: @MainActor () -> Void = {}

    @ObservationIgnored private let reviews: ReviewCenter
    @ObservationIgnored private let center: UNUserNotificationCenter
    @ObservationIgnored private let clock: @MainActor () -> Date
    @ObservationIgnored private var runs = ReminderRuns()
    @ObservationIgnored private var started = false
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "reminder"
    )

    /// Sets itself as the notification delegate right away, so a click that launched the app reaches
    /// it (create it before `applicationDidFinishLaunching` returns).
    init(reviews: ReviewCenter, center: UNUserNotificationCenter = .current(), clock: @escaping @MainActor () -> Date = { Date() }) {
        self.reviews = reviews
        self.center = center
        self.clock = clock
        super.init()
        center.delegate = self
    }

    /// Criterion 39 (H1): reschedules now and on every later change. Call once at launch, after
    /// `ReviewCenter.start()`.
    func start() {
        guard !started else { return }
        started = true
        observeChanges()
        reschedule()
    }

    // MARK: - Switches (A1, O5)

    /// `reminder.isOn` as stored (door 4).
    var isOn: Bool {
        _ = reviews.settingsRevision
        return reviews.settings.reminderIsOn
    }

    /// What the A1 switch shows: on while the system answers the request, unless turned off meanwhile.
    var showsOn: Bool { isOn || (isTurningOn && wantsOn) }

    /// `reminder.minutes` (door 4), minutes since local 0:00.
    var minutes: Int {
        _ = reviews.settingsRevision
        return reviews.settings.reminderMinutes
    }

    /// Criterion 36 (AD-120): A1 shows the denied line with "Abrir Ajustes do Sistema".
    var showsDeniedLine: Bool { ReminderSwitch.showsDeniedLine(permission: permission) }

    /// The A1 switch, or the O5 switch when the onboarding is concluded (criteria 35, 42).
    func setOn(_ on: Bool) {
        wantsOn = on
        if on {
            Task { await turnOn() }
        } else {
            store(isOn: false)
        }
    }

    /// Criterion 35: asks for the permission only if the system has not decided; denied, the switch
    /// goes back off (criterion 36). Each result is applied only if the switch is still wanted on.
    private func turnOn() async {
        guard !isTurningOn else { return }
        isTurningOn = true
        defer { isTurningOn = false }
        let current = await readPermission()
        setPermission(current)
        switch ReminderSwitch.turnOn(permission: current) {
        case .on:
            store(isOn: ReminderSwitch.afterRequest(granted: true, stillWanted: wantsOn))
        case .denied:
            store(isOn: false)
        case .requestPermission:
            let granted: Bool
            do {
                granted = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
                granted = false
            }
            setPermission(await readPermission())
            store(isOn: ReminderSwitch.afterRequest(granted: granted, stillWanted: wantsOn))
        }
    }

    /// A1 "Horário" (criterion 34).
    func setMinutes(_ minutes: Int) {
        guard minutes != self.minutes else { return }
        reviews.updateSettings { $0.reminderMinutes = minutes }
    }

    /// Reads the permission again (A1 becoming key, e.g. back from System Settings). Denied while the
    /// switch is on turns it off (criterion 36). Never asks.
    func refreshPermission() async {
        let current = await readPermission()
        setPermission(current)
        if ReminderSwitch.turnsOff(isOn: isOn, permission: current) {
            store(isOn: false)
        }
    }

    /// "Abrir Ajustes do Sistema": the Notifications pane of System Settings, on Verbula when the
    /// system knows the app (AD-120).
    func openNotificationSettings() {
        var address = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        if let id = Bundle.main.bundleIdentifier { address += "?id=\(id)" }
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }

    private func store(isOn: Bool) {
        guard isOn != reviews.settings.reminderIsOn else { return }
        // Bumps `settingsRevision`: the observer reschedules (turning off removes everything).
        reviews.updateSettings { $0.reminderIsOn = isOn }
    }

    // MARK: - Rescheduling (criterion 39)

    /// Every input of the plan: the review clock (midnight, wake), the queue, the active language,
    /// and the settings (switch, time, limits).
    private func observeChanges() {
        withObservationTracking {
            _ = reviews.now
            _ = reviews.vocabulary.revision
            _ = reviews.studyLanguages.active
            _ = reviews.settingsRevision
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.reschedule()
                self?.observeChanges()
            }
        }
    }

    /// Runs now, or once more after the run in progress (H3).
    func reschedule() {
        guard runs.request() else { return }
        Task { await runInSeries() }
    }

    private func runInSeries() async {
        repeat {
            await run()
        } while runs.finish()
    }

    /// One reschedule: reads the state now, removes every pending reminder and adds the plan's.
    private func run() async {
        let current = await readPermission()
        setPermission(current)
        let settings = reviews.settings
        if ReminderSwitch.turnsOff(isOn: settings.reminderIsOn, permission: current) {
            // Criterion 36: denied in System Settings; the switch shows off. This bumps the
            // settings, so one more run follows and finds it off.
            store(isOn: false)
        }

        let now = clock()
        let day = ReviewDay(now: now, calendar: reviews.calendar)
        let active = reviews.studyLanguages.active
        let schedules = ReminderSwitch.schedules(isOn: settings.reminderIsOn, permission: current) && active != nil
        var counts: [Int] = []
        var languageName = ""
        if schedules, let active {
            // Counted with this run's `now`, not the last tick, so the plan's "today" and its counts
            // are the same day (H2).
            let state = reviews.snapshot(studyLanguageID: active.id)
            counts = ReviewQueue.dailyCounts(
                items: state.items, logs: state.logs, limits: state.limits, calendar: reviews.calendar, now: now
            ).map(\.count)
            languageName = LanguageNames.lowercased(Locale.Language(identifier: active.studyLanguage))
        }
        let previous = settings.reminderLastScheduledFire
        let plan = ReminderPlan(
            isOn: schedules,
            reminderMinutes: settings.reminderMinutes,
            day: day,
            dueCounts: counts,
            lastScheduledFire: previous,
            languageName: languageName
        )

        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(ReminderPlan.identifierPrefix) }
        if !pending.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: pending)
        }

        var lastScheduledFire = plan.lastScheduledFire
        for request in plan.requests {
            do {
                try await center.add(Self.notificationRequest(request))
            } catch {
                logger.error("Scheduling \(request.identifier, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                // Today's reminder was not added, so it must not block a later one today.
                if day.contains(request.fireDate) {
                    lastScheduledFire = previous.flatMap { day.contains($0) && $0 <= now ? $0 : nil }
                }
            }
        }
        settings.reminderLastScheduledFire = lastScheduledFire
    }

    private static func notificationRequest(_ request: ReminderRequest) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: request.fireComponents, repeats: false)
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger)
    }

    /// Only a change notifies A1.
    private func setPermission(_ value: NotificationPermission) {
        if permission != value { permission = value }
    }

    private func readPermission() async -> NotificationPermission {
        let status = await center.notificationSettings().authorizationStatus
        return switch status {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    // MARK: - UNUserNotificationCenterDelegate (criterion 41)

    /// With Verbula in front the reminder still shows as a banner.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        Self.isReminder(notification.request.identifier) ? [.banner, .list, .sound] : []
    }

    /// Clicking the reminder opens the main window on Review.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard Self.isReminder(response.notification.request.identifier),
              response.actionIdentifier == UNNotificationDefaultActionIdentifier
        else { return }
        await MainActor.run { onOpenReview() }
    }

    private nonisolated static func isReminder(_ identifier: String) -> Bool {
        identifier.hasPrefix(ReminderPlan.identifierPrefix)
    }
}
