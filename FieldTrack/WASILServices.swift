import SwiftUI
import CoreLocation
import MapKit
import LocalAuthentication
import UIKit

// MARK: - Navigation Tab Bar Visibility State

@Observable
final class WASILNavigationState {
    var detailDepth: Int = 0
    var isTabBarHidden: Bool { detailDepth > 0 }
}

private struct WASILHidesTabBarModifier: ViewModifier {
    @Environment(WASILNavigationState.self) private var navState: WASILNavigationState?
    @State private var didIncrement = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if !didIncrement {
                    didIncrement = true
                    navState?.detailDepth += 1
                }
            }
            .onDisappear {
                if didIncrement {
                    didIncrement = false
                    if let navState {
                        navState.detailDepth = max(0, navState.detailDepth - 1)
                    }
                }
            }
    }
}

extension View {
    func wasilHidesTabBar() -> some View {
        modifier(WASILHidesTabBarModifier())
    }
}

// MARK: - WhatsApp & Quick Communication Helpers

enum WASILQuickActions {
    /// Normalizes local Saudi (05x...) and international numbers for WhatsApp deep links.
    static func whatsAppURL(phone: String, message: String? = nil) -> URL? {
        var digits = phone.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }

        if digits.hasPrefix("00") {
            digits.removeFirst(2)
        } else if digits.hasPrefix("05") && digits.count == 10 {
            digits = "966" + String(digits.dropFirst())
        } else if digits.hasPrefix("5") && digits.count == 9 {
            digits = "966" + digits
        }

        var components = URLComponents(string: "https://wa.me/\(digits)")
        if let message, !message.isEmpty {
            components?.queryItems = [URLQueryItem(name: "text", value: message)]
        }
        return components?.url
    }

    static func telURL(phone: String) -> URL? {
        let cleaned = phone.filter { $0.isNumber || $0 == "+" }
        guard !cleaned.isEmpty else { return nil }
        return URL(string: "tel:\(cleaned)")
    }
}

// MARK: - One-Tap Current Location & Reverse Geocoding

struct CapturedLocationResult {
    let latitude: Double
    let longitude: Double
    let city: String
    let address: String
}

@Observable
final class WASILLocationCapture: NSObject, CLLocationManagerDelegate {
    var isCapturing = false
    var errorMessage: String?

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func captureCurrentLocation() async -> CapturedLocationResult? {
        isCapturing = true
        errorMessage = nil
        defer { isCapturing = false }

        do {
            let status = manager.authorizationStatus
            if status == .denied || status == .restricted {
                errorMessage = String(localized: "Location access is disabled. Enable it in iPhone Settings to capture GPS coordinates.")
                return nil
            }

            let location = try await requestSingleLocation()
            let geocoded = await reverseGeocode(location)
            return CapturedLocationResult(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                city: geocoded.city,
                address: geocoded.address
            )
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func requestSingleLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            let status = manager.authorizationStatus
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            let cont = continuation
            continuation = nil
            cont?.resume(throwing: LocationError.denied)
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let cont = continuation else { return }
        continuation = nil
        if let loc = locations.first {
            cont.resume(returning: loc)
        } else {
            cont.resume(throwing: LocationError.unavailable)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(throwing: error)
    }

    private func reverseGeocode(_ location: CLLocation) async -> (city: String, address: String) {
        if #available(iOS 26.0, *) {
            if let request = MKReverseGeocodingRequest(location: location) {
                if let mapItems = try? await request.mapItems, let first = mapItems.first {
                    let city = first.addressRepresentations?.cityName ?? ""
                    let address = first.address?.shortAddress ?? first.address?.fullAddress ?? ""
                    return (city, address)
                }
            }
            return ("", "")
        } else {
            return await legacyReverseGeocode(location)
        }
    }

    @available(iOS, deprecated: 26.0)
    private func legacyReverseGeocode(_ location: CLLocation) async -> (city: String, address: String) {
        let geocoder = CLGeocoder()
        guard let placemark = try? await geocoder.reverseGeocodeLocation(location).first else {
            return ("", "")
        }
        let city = placemark.locality ?? placemark.administrativeArea ?? ""
        let addressParts = [placemark.subLocality, placemark.thoroughfare, placemark.subThoroughfare]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return (city, addressParts.joined(separator: ", "))
    }

    enum LocationError: LocalizedError {
        case denied
        case unavailable

        var errorDescription: String? {
            switch self {
            case .denied:
                return String(localized: "Location access is disabled. Enable it in iPhone Settings to capture GPS coordinates.")
            case .unavailable:
                return String(localized: "Could not determine your current location. Please try again.")
            }
        }
    }
}

// MARK: - Company Profile for Branded PDFs

struct WASILCompanyProfile {
    static let nameKey = "wasilCompanyName"
    static let vatKey = "wasilCompanyVAT"
    static let phoneKey = "wasilCompanyPhone"
    static let emailKey = "wasilCompanyEmail"
    static let addressKey = "wasilCompanyAddress"

    var name: String
    var vatNumber: String
    var phone: String
    var email: String
    var address: String

    static var current: WASILCompanyProfile {
        let defaults = UserDefaults.standard
        let storedName = defaults.string(forKey: nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return WASILCompanyProfile(
            name: storedName.isEmpty ? "WASIL" : storedName,
            vatNumber: defaults.string(forKey: vatKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            phone: defaults.string(forKey: phoneKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            email: defaults.string(forKey: emailKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            address: defaults.string(forKey: addressKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
    }

    static var logoFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("wasil-company-logo.png")
    }

    static func loadLogo() -> UIImage? {
        guard let data = try? Data(contentsOf: logoFileURL) else { return nil }
        return UIImage(data: data)
    }

    static func saveLogo(_ image: UIImage) {
        if let data = image.pngData() {
            try? data.write(to: logoFileURL, options: .atomic)
        }
    }

    static func clearLogo() {
        try? FileManager.default.removeItem(at: logoFileURL)
    }
}

// MARK: - Face ID / Device Passcode App Lock

@Observable
final class WASILSecurityManager {
    var isLocked = false
    var authError: String?

    var isLockEnabled: Bool {
        UserDefaults.standard.bool(forKey: "wasilAppLockEnabled")
    }

    func lockIfEnabled() {
        if isLockEnabled {
            isLocked = true
            authError = nil
        }
    }

    func authenticate() async {
        let context = LAContext()
        context.localizedCancelTitle = String(localized: "Cancel")
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Device has no biometric or passcode configured; unlock gracefully.
            isLocked = false
            return
        }

        do {
            let reason = String(localized: "Unlock WASIL to access your customer and sales data.")
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            if success {
                isLocked = false
                authError = nil
            }
        } catch {
            authError = error.localizedDescription
        }
    }
}

struct WASILLockOverlayView: View {
    let security: WASILSecurityManager

    var body: some View {
        ZStack {
            WASILTheme.canvas.ignoresSafeArea()
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(WASILTheme.accent.opacity(0.16))
                        .frame(width: 92, height: 92)
                    Image(systemName: "faceid")
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(WASILTheme.accent)
                }

                VStack(spacing: 6) {
                    Text("WASIL is Locked")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(WASILTheme.inkPrimary)
                    Text("Authenticate with Face ID or Passcode to continue.")
                        .font(.subheadline)
                        .foregroundStyle(WASILTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                }

                if let authError = security.authError {
                    Text(authError)
                        .font(.caption)
                        .foregroundStyle(WASILTheme.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Button {
                    Task { await security.authenticate() }
                } label: {
                    Label("Unlock", systemImage: "lock.open.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 30)
                        .padding(.vertical, 14)
                        .background(WASILTheme.accentGradient)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(28)
        }
        .task {
            await security.authenticate()
        }
    }
}

// MARK: - Active Visit Check-in Store

struct WASILCheckInDraft: Identifiable {
    let id = UUID()
    let organizationID: UUID
    let startTime: Date
    let endTime: Date
    let visitType: String
}

enum WASILCheckInKeys {
    static let orgID = "wasilActiveCheckInOrgID"
    static let startTime = "wasilActiveCheckInStartTime"
    static let visitType = "wasilActiveCheckInVisitType"
}

enum WASILTargetKeys {
    static let monthlyVisits = "wasilMonthlyVisitTarget"
    static let monthlySales = "wasilMonthlySalesTarget"
}
