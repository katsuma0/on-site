/* The folder the app and its Home Screen widget share on this device: one
   small file about the next trips, and one photo. The app writes it
   (WidgetFeed.swift), the widget reads it (ONsiteWidget.swift). Both targets
   compile this file. Without the App Group in the signing profile there is
   no folder, and the widget says to plan a trip. */

import Foundation

struct WidgetData: Codable, Equatable {
    struct Trip: Codable, Equatable {
        var id: String
        var park: String
        var place: String
        var from: String   // yyyy-mm-dd
        var to: String
    }
    var lang = "en"
    var trips: [Trip] = []
    var photoKey = ""
    var photoTitle = ""
    var photoPark = ""
}

enum WidgetStore {
    static let group = "group.ca.katsuma.onsite"
    static let kind = "ONsiteWidget"

    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }
    private static var dataURL: URL? { folder?.appendingPathComponent("widget.json") }
    static var photoURL: URL? { folder?.appendingPathComponent("widget.jpg") }

    static func read() -> WidgetData {
        guard let url = dataURL, let raw = try? Data(contentsOf: url),
              let data = try? JSONDecoder().decode(WidgetData.self, from: raw) else { return WidgetData() }
        return data
    }

    /// True when anything changed.
    static func write(_ data: WidgetData, photo: Data?) -> Bool {
        guard let dataURL = dataURL, let photoURL = photoURL else { return false }
        let oldPhoto = try? Data(contentsOf: photoURL)
        guard data != read() || photo != oldPhoto else { return false }
        if let photo = photo {
            try? photo.write(to: photoURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: photoURL)
        }
        guard let raw = try? JSONEncoder().encode(data) else { return false }
        return (try? raw.write(to: dataURL, options: .atomic)) != nil
    }
}
