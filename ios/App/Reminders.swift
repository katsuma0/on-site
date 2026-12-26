/* Booking reminders. A trip in the Journal can remind its owner at 6:45 a.m.
   Eastern on the morning Ontario Parks opens booking for its dates. The page
   works out the day and sends the whole list each time ("reminders"); this
   file makes the pending notifications match it, so a trip that was deleted
   or booked takes its reminder with it. Everything is a local notification,
   made and kept on the device. Permission is asked only when the reader turns
   on Remind me, never at launch. Tapping one opens its trip. */

import Foundation
import UserNotifications

final class BookingReminders: NSObject, UNUserNotificationCenterDelegate {
    static let shared = BookingReminders()

    private static let prefix = "booking:"
    private let center = UNUserNotificationCenter.current()
    private var latest = 0   // a newer list from the page replaces an older one still being filed

    /// Before launch finishes, so a tap that starts the app is not missed.
    func activate() {
        center.delegate = self
    }

    // MARK: from the page

    func update(from body: Any) {
        guard let message = body as? [String: Any] else { return }
        let items = message["items"] as? [[String: Any]] ?? []
        latest += 1
        let turn = latest
        if message["ask"] as? Bool == true {
            center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
                DispatchQueue.main.async {
                    self?.report(granted ? "granted" : "denied")
                    if granted { self?.file(items, turn: turn) }
                }
            }
        } else {
            center.getNotificationSettings { [weak self] settings in
                let status = settings.authorizationStatus
                DispatchQueue.main.async {
                    switch status {
                    case .notDetermined:
                        self?.report("unasked")
                    case .denied:
                        self?.report("denied")
                    default:
                        self?.report("granted")
                        self?.file(items, turn: turn)
                    }
                }
            }
        }
    }

    private func report(_ state: String) {
        WebRouter.shared.coordinator?.evaluate(
            "typeof window.onsiteReminderState === 'function' && window.onsiteReminderState('\(state)')")
    }

    private func file(_ items: [[String: Any]], turn: Int) {
        guard turn == latest else { return }
        // iOS keeps at most 64 pending notifications for an app
        let requests = items.prefix(60).compactMap { Self.request(for: $0) }
        let wanted = Set(requests.map { $0.identifier })
        center.getPendingNotificationRequests { [weak self] pending in
            let stale = pending.map { $0.identifier }
                .filter { $0.hasPrefix(Self.prefix) && !wanted.contains($0) }
            DispatchQueue.main.async {
                guard let self = self, turn == self.latest else { return }
                if !stale.isEmpty { self.center.removePendingNotificationRequests(withIdentifiers: stale) }
                // the same identifier replaces the request already there
                for request in requests { self.center.add(request, withCompletionHandler: nil) }
            }
        }
    }

    private static func request(for item: [String: Any]) -> UNNotificationRequest? {
        guard let id = item["id"] as? String, !id.isEmpty,
              let day = item["day"] as? String,
              let title = item["title"] as? String else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }

        // the clock in Ontario, wherever the device happens to be that day
        var when = DateComponents()
        when.calendar = Calendar(identifier: .gregorian)
        when.timeZone = TimeZone(identifier: "America/Toronto")
        when.year = parts[0]
        when.month = parts[1]
        when.day = parts[2]
        when.hour = item["hour"] as? Int ?? 6
        when.minute = item["minute"] as? Int ?? 45
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        guard trigger.nextTriggerDate() != nil else { return nil }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = item["body"] as? String ?? ""
        content.sound = .default
        return UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger)
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, identifier.hasPrefix(Self.prefix) {
            let trip = String(identifier.dropFirst(Self.prefix.count))
            DispatchQueue.main.async { WebRouter.shared.openTrip(trip) }
        }
        completionHandler()
    }
}
