/* What the page hands the Home Screen widget: the next few trips and one
   photo of a site its owner likes. It is written to the folder the app and
   its widget share on this device (WidgetStore.swift), and the widget is
   redrawn only when something changed. Nothing is sent anywhere. */

import Foundation
import WidgetKit

enum WidgetFeed {
    private static let queue = DispatchQueue(label: "ca.katsuma.onsite.widgetfeed", qos: .utility)

    static func update(from body: Any) {
        guard let message = body as? [String: Any] else { return }
        let trips = (message["trips"] as? [[String: Any]] ?? []).compactMap { trip -> WidgetData.Trip? in
            guard let id = trip["id"] as? String, let park = trip["park"] as? String,
                  let from = trip["from"] as? String, let to = trip["to"] as? String else { return nil }
            return WidgetData.Trip(id: id, park: park, place: trip["place"] as? String ?? "", from: from, to: to)
        }
        let photo = (message["photo"] as? String).flatMap { $0.isEmpty ? nil : Data(base64Encoded: $0) }
        let data = WidgetData(lang: (message["lang"] as? String) == "fr" ? "fr" : "en",
                              trips: trips,
                              photoKey: photo == nil ? "" : message["photoKey"] as? String ?? "",
                              photoTitle: photo == nil ? "" : message["photoTitle"] as? String ?? "",
                              photoPark: photo == nil ? "" : message["photoPark"] as? String ?? "")
        queue.async {
            if WidgetStore.write(data, photo: photo) {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetStore.kind)
            }
        }
    }
}
