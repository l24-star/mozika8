import Foundation
import AuthenticationServices
import UIKit

enum CloudConfig {
    /// Optional. Leave empty to keep MOZIKA 8 fully local-first.
    /// Add your own Supabase project URL + anon key to enable Google sign-in and sync.
    static let supabaseUrl = "https://eyfampwpkesnrrilrymt.supabase.co"
    static let supabaseAnonKey = "sb_publishable_tQGbv7BZ4JLLQ3XOtja_pw_VYdbOyuc"

    static var configured: Bool {
        supabaseUrl.hasPrefix("https://") && !supabaseAnonKey.isEmpty
    }

    static let redirectURL = "mozika8://auth"
}

@MainActor
final class Cloud: NSObject, ObservableObject {
    static let shared = Cloud()

    @Published private(set) var email: String = ""
    @Published private(set) var signedIn: Bool = false
    @Published private(set) var syncing: Bool = false

    private var accessToken: String?
    private var refreshToken: String?
    private var expiresAt: Double = 0
    private var userId: String = ""
    private var session: ASWebAuthenticationSession?

    private let defaults = UserDefaults.standard
    private let sessionKey = "mozika8.session"

    override init() {
        super.init()
        restore()
    }

    // MARK: - persisted session

    private func restore() {
        guard let data = defaults.data(forKey: sessionKey),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        accessToken = json["access"] as? String
        refreshToken = json["refresh"] as? String
        expiresAt = json["expires"] as? Double ?? 0
        email = json["email"] as? String ?? ""
        userId = json["uid"] as? String ?? ""
        signedIn = !(accessToken ?? "").isEmpty
    }

    private func persist() {
        let json: [String: Any] = [
            "access": accessToken ?? "",
            "refresh": refreshToken ?? "",
            "expires": expiresAt,
            "email": email,
            "uid": userId
        ]
        if let data = try? JSONSerialization.data(withJSONObject: json) {
            defaults.set(data, forKey: sessionKey)
        }
    }

    // MARK: - sign in

    func signIn() async {
        guard CloudConfig.configured else {
            Store.shared.notify("Cloud is not configured in this build. MOZIKA 8 works fully offline.")
            return
        }
        guard let authURL = URL(string:
            "\(CloudConfig.supabaseUrl)/auth/v1/authorize?provider=google" +
            "&redirect_to=\(CloudConfig.redirectURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" +
            "&flow_type=implicit") else { return }

        let token = await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: "mozika8"
            ) { callback, _ in
                continuation.resume(returning: callback?.absoluteString)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(returning: nil)
            }
        }
        self.session = nil

        guard let token, let url = URL(string: token), let fragment = url.fragment ?? url.query else {
            Store.shared.notify("Google sign-in was cancelled.")
            return
        }
        if !parse(fragment) {
            Store.shared.notify("Sign-in did not complete.")
            return
        }
        await loadUser()
        await syncNow()
        Store.shared.notify("Signed in as \(email)")
    }

    func signOut() {
        accessToken = nil
        refreshToken = nil
        expiresAt = 0
        email = ""
        userId = ""
        signedIn = false
        defaults.removeObject(forKey: sessionKey)
    }

    private func parse(_ fragment: String) -> Bool {
        var map: [String: String] = [:]
        for part in fragment.split(separator: "&") {
            let pieces = part.split(separator: "=", maxSplits: 1)
            guard pieces.count == 2 else { continue }
            let key = String(pieces[0])
            let value = String(pieces[1]).removingPercentEncoding ?? String(pieces[1])
            map[key] = value
        }
        guard let access = map["access_token"], !access.isEmpty else { return false }
        accessToken = access
        refreshToken = map["refresh_token"]
        expiresAt = Date().timeIntervalSince1970 + (Double(map["expires_in"] ?? "") ?? 3600)
        persist()
        signedIn = true
        return true
    }

    // MARK: - REST

    private func refreshIfNeeded() async -> Bool {
        guard let token = accessToken, !token.isEmpty else { return false }
        if Date().timeIntervalSince1970 < expiresAt - 60 { return true }
        guard let refresh = refreshToken, !refresh.isEmpty else { return false }

        guard let url = URL(string: "\(CloudConfig.supabaseUrl)/auth/v1/token?grant_type=refresh_token") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(CloudConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["refresh_token": refresh])

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode < 300,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }

        accessToken = json["access_token"] as? String ?? accessToken
        if let newRefresh = json["refresh_token"] as? String, !newRefresh.isEmpty { refreshToken = newRefresh }
        expiresAt = Date().timeIntervalSince1970 + (json["expires_in"] as? Double ?? 3600)
        persist()
        return true
    }

    private func loadUser() async {
        guard await refreshIfNeeded(), let token = accessToken else { return }
        guard let url = URL(string: "\(CloudConfig.supabaseUrl)/auth/v1/user") else { return }
        var request = URLRequest(url: url)
        request.setValue(CloudConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        email = json["email"] as? String ?? email
        userId = json["id"] as? String ?? userId
        persist()
    }

    // MARK: - sync

    func syncNow() async {
        guard CloudConfig.configured, signedIn else { return }
        guard await refreshIfNeeded(), let token = accessToken else { return }
        syncing = true
        defer { syncing = false }

        // pull
        if let url = URL(string: "\(CloudConfig.supabaseUrl)/rest/v1/mozika8_state?select=data&user_id=eq.\(userId)") {
            var request = URLRequest(url: url)
            request.setValue(CloudConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let (data, _) = try? await URLSession.shared.data(for: request) {
                mergeRemote(data)
            }
        }

        // push
        if let url = URL(string: "\(CloudConfig.supabaseUrl)/rest/v1/mozika8_state?on_conflict=user_id") {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue(CloudConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
            let payload: [String: Any] = [
                "user_id": userId,
                "data": buildPayload(),
                "updated_at": Date().timeIntervalSince1970 * 1000
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
            _ = try? await URLSession.shared.data(for: request)
        }

        Store.shared.lastSync = Date().timeIntervalSince1970 * 1000
        Store.shared.save()
        Store.shared.notify("Synced just now.")
    }

    private func buildPayload() -> [String: Any] {
        let store = Store.shared
        return [
            "app": "MOZIKA 8",
            "version": 1,
            "favorites": Array(store.favorites),
            "history": store.history,
            "playlists": store.playlists.map { playlist in
                ["id": playlist.id, "name": playlist.name,
                 "trackIds": playlist.trackIds, "createdAt": playlist.createdAt]
            },
            "prefs": ["theme": store.theme]
        ]
    }

    private func mergeRemote(_ data: Data) {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let row = rows.first,
              let payload = row["data"] as? [String: Any] else { return }
        let store = Store.shared

        if let favorites = payload["favorites"] as? [String] {
            store.addFavorites(Set(favorites))
        }

        if let playlists = payload["playlists"] as? [[String: Any]] {
            for item in playlists {
                guard let id = item["id"] as? String,
                      !store.playlists.contains(where: { $0.id == id }) else { continue }
                let playlist = Playlist(
                    id: id,
                    name: item["name"] as? String ?? "Playlist",
                    trackIds: item["trackIds"] as? [String] ?? [],
                    createdAt: item["createdAt"] as? Double ?? Date().timeIntervalSince1970 * 1000
                )
                store.importPlaylist(playlist)
            }
        }
    }
}

extension Cloud: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.keyWindow ?? UIWindow()
    }
}
