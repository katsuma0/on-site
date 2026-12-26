/* Near me, on the Map tab: the five parks closest to where the reader is.
   Location is asked for only when the button is tapped, read once at about a
   kilometre's accuracy, compared with the pins on this device, and forgotten.
   It is never stored and never sent. Distances are straight lines. */

import SwiftUI
import MapKit
import CoreLocation

struct NearPark: Identifiable {
    let park: MapPark
    let kilometres: Double
    var id: String { park.slug }

    var distance: String {
        kilometres < 1 ? "< 1 km" : "\(Int(kilometres.rounded())) km"
    }
}

final class NearMe: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Problem { case off, failed }

    @Published var closest: [NearPark] = []
    @Published var searching = false
    @Published var problem: Problem?
    /// Where to point the map once there is an answer.
    @Published var area: MKMapRect?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func find() {
        guard !searching else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            searching = true
            manager.requestWhenInUseAuthorization()   // the answer arrives below
        case .authorizedWhenInUse, .authorizedAlways:
            searching = true
            manager.requestLocation()
        default:
            problem = .off
        }
    }

    func clear() {
        closest = []
        area = nil
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // also called once when the manager is made; only a tap starts a search
        guard searching else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            break
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            searching = false   // a No is an answer, not an error to report
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard searching, let here = locations.last else { return }
        searching = false
        let near = MapPark.all
            .map { park -> NearPark in
                let there = CLLocation(latitude: park.latitude, longitude: park.longitude)
                return NearPark(park: park, kilometres: here.distance(from: there) / 1_000)
            }
            .sorted { $0.kilometres < $1.kilometres }
            .prefix(5)
        var rect = MKMapRect(origin: MKMapPoint(here.coordinate), size: MKMapSize(width: 0, height: 0))
        for item in near {
            rect = rect.union(MKMapRect(origin: MKMapPoint(item.park.coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        closest = Array(near)
        area = rect.insetBy(dx: -rect.size.width * 0.25 - 20_000, dy: -rect.size.height * 0.6 - 20_000)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard searching else { return }
        searching = false
        problem = .failed
    }
}

/// The button that starts it.
struct NearMeButton: View {
    let lang: String
    let searching: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if searching {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "location")
                }
                Text(lang == "fr" ? "Près de moi" : "Near me")
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(GlassCard(radius: 24))
        .disabled(searching)
    }
}

/// The closest parks, nearest first.
struct NearCard: View {
    let parks: [NearPark]
    let lang: String
    let onPick: (MapPark) -> Void
    let onClose: () -> Void

    private var fr: Bool { lang == "fr" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(fr ? "Les parcs les plus proches" : "Closest parks")
                        .font(.title3.weight(.semibold))
                    Text(fr ? "À vol d’oiseau" : "In a straight line")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -8)
                .padding(.trailing, -8)
                .accessibilityLabel(fr ? "Fermer" : "Close")
            }
            .padding(.bottom, 6)
            ForEach(parks) { item in
                Button { onPick(item.park) } label: {
                    HStack {
                        Text(item.park.name)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 12)
                        Text(item.distance)
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { Divider() }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
        .modifier(GlassCard())
    }
}
