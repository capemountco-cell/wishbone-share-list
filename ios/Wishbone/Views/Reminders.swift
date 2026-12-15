import SwiftUI
import UIKit
import UserNotifications

/// Local notifications for gifts: one per item, replaced when it's set again.
@MainActor
enum ItemReminders {
    enum Outcome { case scheduled, denied, failed }

    static func schedule(_ plan: ReminderPlan, for target: ReminderTarget, item: WishItem, listName: String) async -> Outcome {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return .denied }

        let content = UNMutableNotificationContent()
        content.title = item.displayTitle
        content.subtitle = listName
        let brand: String? = item.displayBrand == "Unknown" ? nil : item.displayBrand
        var body = [WishLogic.formatPrice(item.price), brand].compactMap { $0 }.joined(separator: " · ")
        body += body.isEmpty ? "Tap to take another look." : ". Tap to take another look."
        content.body = body
        content.sound = .default
        content.threadIdentifier = target.listID.uuidString
        var info: [String: Any] = target.userInfo
        info["day"] = plan.day.timeIntervalSince1970
        info["hour"] = plan.hour
        info["minute"] = plan.minute
        info["repeat"] = plan.repeats.rawValue
        content.userInfo = info

        let trigger = UNCalendarNotificationTrigger(dateMatching: plan.triggerComponents(), repeats: plan.repeats != .once)
        let request = UNNotificationRequest(identifier: target.identifier, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [target.identifier])
        do {
            try await center.add(request)
            return .scheduled
        } catch {
            return .failed
        }
    }

    /// The reminder still waiting to go off for this gift, if any.
    static func pending(itemID: String) async -> ReminderPlan? {
        let id = ReminderTarget.prefix + itemID
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard let info = requests.first(where: { $0.identifier == id })?.content.userInfo,
              let day = info["day"] as? Double, let hour = info["hour"] as? Int, let minute = info["minute"] as? Int
        else { return nil }
        let repeats = (info["repeat"] as? String).flatMap(ReminderPlan.Repeat.init(rawValue:)) ?? .once
        return ReminderPlan(day: Date(timeIntervalSince1970: day), hour: hour, minute: minute, repeats: repeats)
    }

    static func cancel(itemID: String) {
        let id = ReminderTarget.prefix + itemID
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Where a tapped reminder should take the person.
@MainActor
@Observable
final class ReminderRouter {
    static let shared = ReminderRouter()
    var target: ReminderTarget?
}

/// Shows reminders while the app is open and routes taps to the gift.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let target = ReminderTarget(userInfo: response.notification.request.content.userInfo) else { return }
        await MainActor.run { ReminderRouter.shared.target = target }
    }
}

/// Pick a day, a time and how often: "You'll be notified Today 8:00 PM".
struct ReminderSheet: View {
    let item: WishItem
    let existing: ReminderPlan?
    let onSet: (ReminderPlan) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var day: Date
    @State private var hour: Int
    @State private var minute: Int
    @State private var repeats: ReminderPlan.Repeat
    @State private var showCalendar = false
    @State private var customTime = false
    @State private var now = Date()

    private let calendar = Calendar.current

    init(item: WishItem, existing: ReminderPlan?, onSet: @escaping (ReminderPlan) -> Void, onRemove: @escaping () -> Void) {
        self.item = item
        self.existing = existing
        self.onSet = onSet
        self.onRemove = onRemove
        let start = Self.defaultPlan()
        let plan = existing ?? start
        _day = State(initialValue: plan.day)
        _hour = State(initialValue: plan.hour)
        _minute = State(initialValue: plan.minute)
        _repeats = State(initialValue: plan.repeats)
        _customTime = State(initialValue: !ReminderPlan.quickTimes.contains { $0.hour == plan.hour && $0.minute == plan.minute })
    }

    /// The next quick time today, or tomorrow morning.
    private static func defaultPlan() -> ReminderPlan {
        let cal = Calendar.current
        let now = Date()
        let h = cal.component(.hour, from: now), m = cal.component(.minute, from: now)
        if let next = ReminderPlan.quickTimes.first(where: { $0.hour > h || ($0.hour == h && $0.minute > m) }) {
            return ReminderPlan(day: now, hour: next.hour, minute: next.minute)
        }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        return ReminderPlan(day: tomorrow, hour: 9, minute: 0)
    }

    private var plan: ReminderPlan { ReminderPlan(day: day, hour: hour, minute: minute, repeats: repeats) }

    private var week: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    daySection
                    timeSection
                    repeatSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 16)
            }
            footer
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: showCalendar)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: customTime)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Remind me")
                    .font(.wb(.title2, .black))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text(item.displayTitle)
                    .font(.wb(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            CloseButton { dismiss() }
        }
    }

    // MARK: Day

    private var daySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionLabel("Day")
                Spacer()
                Button {
                    showCalendar.toggle()
                } label: {
                    Label(showCalendar ? "This week" : "Calendar", systemImage: showCalendar ? "rectangle.grid.1x2" : "calendar")
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Theme.primaryInk)
                        .frame(minHeight: 44)
                }
            }
            if showCalendar {
                DatePicker("Day", selection: $day, in: calendar.startOfDay(for: now)..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Theme.primary)
                    .labelsHidden()
                    .padding(8)
                    .wbCard(radius: 20)
            } else {
                HStack(spacing: 6) {
                    ForEach(week, id: \.self) { d in
                        dayChip(d)
                    }
                }
            }
        }
    }

    private func dayChip(_ d: Date) -> some View {
        let on = calendar.isDate(d, inSameDayAs: day)
        let isToday = calendar.isDate(d, inSameDayAs: now)
        return Button {
            day = d
            Haptics.tap()
        } label: {
            VStack(spacing: 2) {
                Text(isToday ? "Today" : d.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.wb(.caption2, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(d.formatted(.dateTime.day()))
                    .font(.wb(.title3, .black))
            }
            .foregroundStyle(on ? .white : Theme.text)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(on ? Theme.text : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Theme.text : Theme.border, lineWidth: 2))
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel(isToday ? "Today" : d.formatted(.dateTime.weekday(.wide).month().day()))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Time

    private var timeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Time")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(ReminderPlan.quickTimes.indices, id: \.self) { i in
                    let t = ReminderPlan.quickTimes[i]
                    let on = !customTime && hour == t.hour && minute == t.minute
                    Button(ReminderPlan.timeText(hour: t.hour, minute: t.minute)) {
                        hour = t.hour
                        minute = t.minute
                        customTime = false
                        Haptics.tap()
                    }
                    .buttonStyle(PillStyle(selected: on))
                }
                Button(customTime ? ReminderPlan.timeText(hour: hour, minute: minute) : "Other…") {
                    customTime = true
                    Haptics.tap()
                }
                .buttonStyle(PillStyle(selected: customTime))
            }
            if customTime {
                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .wbCard(radius: 20)
            }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        } set: { new in
            hour = calendar.component(.hour, from: new)
            minute = calendar.component(.minute, from: new)
        }
    }

    // MARK: Repeat

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Repeat")
            HStack(spacing: 4) {
                ForEach(ReminderPlan.Repeat.allCases) { r in
                    Button(r.label) {
                        repeats = r
                        Haptics.tap()
                    }
                    .buttonStyle(SegmentStyle(selected: repeats == r))
                }
            }
            .padding(4)
            .background(Theme.sunken, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: Footer

    private var footer: some View {
        let valid = plan.isValid(now: Date())
        return VStack(spacing: 12) {
            if valid {
                (Text("You'll be notified ").foregroundStyle(Theme.muted) + Text(plan.summary()).foregroundStyle(Theme.primaryInk))
                    .font(.wb(.body, .heavy))
                    .multilineTextAlignment(.center)
            } else {
                Label("That time has passed. Pick a later one.", systemImage: "clock.badge.exclamationmark")
                    .font(.wb(.subheadline, .heavy))
                    .foregroundStyle(Theme.danger)
            }
            Button {
                onSet(plan)
                dismiss()
            } label: {
                Label(existing == nil ? "Set reminder" : "Update reminder", systemImage: "bell.fill")
            }
            .buttonStyle(.chunky)
            .disabled(!valid)
            if existing != nil {
                Button("Remove reminder") {
                    onRemove()
                    dismiss()
                }
                .font(.wb(.body, .heavy))
                .foregroundStyle(Theme.danger)
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Theme.background.overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 2) })
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.wb(.headline, .black))
            .foregroundStyle(Theme.text)
    }
}

/// A selectable rounded button for times.
private struct PillStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.wb(.body, .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(selected ? .white : Theme.text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(selected ? Theme.text : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Theme.text : Theme.border, lineWidth: 2))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One option in the Repeat control.
private struct SegmentStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.wb(.subheadline, .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(selected ? Theme.text : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                }
            }
            .contentShape(Rectangle())
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
