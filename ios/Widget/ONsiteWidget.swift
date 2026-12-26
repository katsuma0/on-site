/* The Home Screen widget: how long until the next trip, over a photo of a
   site its owner likes. With no trip planned it is the photo, with the site
   and the park; with neither it says to plan a trip. Small and medium on the
   Home Screen, a line or a small card on the Lock Screen. It reads what the
   app left in their shared folder and never uses the network. A tap opens the
   trip or the site in the app. */

import SwiftUI
import UIKit
import WidgetKit

struct TripEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
    let photo: UIImage?

    var fr: Bool { data.lang == "fr" }

    /// The first trip that is not over on this entry's day.
    var trip: WidgetData.Trip? {
        let today = Days.iso(date)
        return data.trips.first { $0.to >= today }
    }

    /// Opens the containing app; the page checks the id before using it.
    var link: URL? {
        var parts = URLComponents()
        parts.scheme = "onsite"
        if let trip = trip {
            parts.host = "trip"
            parts.queryItems = [URLQueryItem(name: "id", value: trip.id)]
        } else if photo != nil, !data.photoKey.isEmpty {
            parts.host = "site"
            parts.queryItems = [URLQueryItem(name: "id", value: data.photoKey)]
        } else {
            return nil
        }
        return parts.url
    }

    func countdown(_ trip: WidgetData.Trip) -> String {
        guard let from = Days.date(trip.from) else { return "" }
        let calendar = Days.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: from).day ?? 0
        if days < 0 { return fr ? "En cours" : "Now" }
        if days == 0 { return fr ? "Aujourd’hui" : "Today" }
        if days == 1 { return fr ? "Demain" : "Tomorrow" }
        return fr ? "Dans \(days) jours" : "In \(days) days"
    }

    func dates(_ trip: WidgetData.Trip) -> String {
        guard let from = Days.date(trip.from) else { return "" }
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
            .locale(Locale(identifier: fr ? "fr_CA" : "en_CA"))
        guard let to = Days.date(trip.to), to > from else { return from.formatted(style) }
        return from.formatted(style) + (fr ? " au " : " to ") + to.formatted(style)
    }
}

/// Trip dates are plain calendar days, in the device's own time zone.
enum Days {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func iso(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ iso: String) -> Date? {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

struct TripProvider: TimelineProvider {
    func placeholder(in context: Context) -> TripEntry {
        TripEntry(date: Date(), data: WidgetData(), photo: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (TripEntry) -> Void) {
        completion(entry(at: Date()))
    }

    /// One entry a day, so the count goes down at midnight on its own; only a
    /// few, since each one carries the photo and a widget has little memory.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TripEntry>) -> Void) {
        let now = entry(at: Date())
        let start = Days.calendar.startOfDay(for: now.date)
        var entries = [now]
        for day in 1...3 {
            if let next = Days.calendar.date(byAdding: .day, value: day, to: start) {
                entries.append(TripEntry(date: next, data: now.data, photo: now.photo))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> TripEntry {
        let data = WidgetStore.read()
        var photo: UIImage?
        if !data.photoKey.isEmpty, let url = WidgetStore.photoURL { photo = UIImage(contentsOfFile: url.path) }
        return TripEntry(date: date, data: data, photo: photo)
    }
}

struct TripWidgetView: View {
    let entry: TripEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    private var onPhoto: Bool { entry.photo != nil }

    var body: some View {
        content
            .widgetURL(entry.link)
            .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            if let trip = entry.trip {
                Text(verbatim: "\(trip.park), \(entry.countdown(trip))")
            } else {
                Text(planTitle)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if let trip = entry.trip {
                    Text(entry.countdown(trip)).font(.headline)
                    Text(trip.park).lineLimit(1)
                    Text(trip.place.isEmpty ? entry.dates(trip) : trip.place)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("ON site").font(.headline)
                    Text(planTitle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            home
                .foregroundStyle(onPhoto && showsBackground ? Color.white : Color.primary)
        }
    }

    private var planTitle: String { entry.fr ? "Planifier un séjour" : "Plan a trip" }

    private var home: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            if let trip = entry.trip {
                Text(entry.countdown(trip))
                    .font(family == .systemMedium ? .title.weight(.bold) : .title2.weight(.bold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(trip.park)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(detail(trip))
                    .font(.footnote)
                    .opacity(0.85)
                    .lineLimit(family == .systemMedium ? 1 : 2)
            } else if onPhoto {
                Text(entry.data.photoTitle)
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                Text(entry.data.photoPark)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
            } else {
                Image(systemName: "tent")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(planTitle)
                    .font(.headline)
                Text(entry.fr ? "Il s’affichera ici." : "It shows up here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ trip: WidgetData.Trip) -> String {
        let dates = entry.dates(trip)
        return trip.place.isEmpty ? dates : dates + " · " + trip.place
    }

    @ViewBuilder
    private var background: some View {
        if let photo = entry.photo {
            // the dark foot keeps the words readable over any photo
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.75)],
                                   startPoint: .top, endPoint: .bottom)
                }
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

@main
struct ONsiteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.kind, provider: TripProvider()) { entry in
            TripWidgetView(entry: entry)
        }
        .configurationDisplayName("Next trip")
        .description("Days until your next trip, over a photo of a site you like.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}
