// AccountService.swift — local-only account profile and license state.
//
// This intentionally does NOT talk to Sapphire's account backend. It mirrors
// the shape of Sapphire's account UI (profile, plan, license key, refresh,
// sign out) while keeping all data on this Mac. License keys are Lantern-local
// demo keys, not Sapphire licenses.

import Foundation
import CryptoKit

enum AccountPlan: String {
    case free
    case pro

    var displayName: String {
        switch self {
        case .free: return "Free Plan"
        case .pro: return "Pro Plan (本地演示)"
        }
    }
}

final class AccountService: ObservableObject {
    static let shared = AccountService()

    private enum DefaultsKey {
        static let signedIn = "lantern.account.signedIn"
        static let displayName = "lantern.account.displayName"
        static let email = "lantern.account.email"
    }

    private enum Keychain {
        static let service = "me.lantern.menubar.account"
        static let account = "lantern-local-license"
    }

    @Published private(set) var isSignedIn: Bool
    @Published private(set) var displayName: String
    @Published private(set) var email: String
    @Published private(set) var licenseKey: String?
    @Published var lastMessage: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isSignedIn = defaults.bool(forKey: DefaultsKey.signedIn)
        self.displayName = defaults.string(forKey: DefaultsKey.displayName) ?? "Jindy"
        self.email = defaults.string(forKey: DefaultsKey.email) ?? "jindy@lantern.local"
        self.licenseKey = Self.readLicense()
    }

    var initials: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "JI" }
        let parts = trimmed.split(separator: " ")
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(trimmed.prefix(2)).uppercased()
    }

    var plan: AccountPlan {
        guard let key = licenseKey, Self.isValidLocalLicense(key) else { return .free }
        return .pro
    }

    var isPro: Bool { plan == .pro }

    var maskedLicenseKey: String? {
        guard let key = licenseKey else { return nil }
        let parts = key.split(separator: "-")
        guard parts.count == 5 else { return key }
        return "LAN-\(parts[1])-\(parts[2])-\(parts[3])-\(parts[4])"
    }

    // MARK: Profile

    func signIn(name: String, email address: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, cleanEmail.contains("@") else {
            lastMessage = "请输入昵称和有效邮箱。"
            return
        }
        displayName = cleanName
        email = cleanEmail
        isSignedIn = true
        defaults.set(true, forKey: DefaultsKey.signedIn)
        defaults.set(cleanName, forKey: DefaultsKey.displayName)
        defaults.set(cleanEmail, forKey: DefaultsKey.email)
        lastMessage = "已登录本地账户。"
    }

    func signOut() {
        isSignedIn = false
        defaults.set(false, forKey: DefaultsKey.signedIn)
        lastMessage = "已退出登录。本地许可证仍保留。"
    }

    func refresh() {
        // No network call by design. Re-read persisted state so the UI can
        // honestly claim it refreshed local data.
        isSignedIn = defaults.bool(forKey: DefaultsKey.signedIn)
        displayName = defaults.string(forKey: DefaultsKey.displayName) ?? displayName
        email = defaults.string(forKey: DefaultsKey.email) ?? email
        licenseKey = Self.readLicense()
        lastMessage = "本地账户状态已刷新。"
    }

    // MARK: License

    @discardableResult
    func applyLicense(_ raw: String) -> Bool {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        if key.hasPrefix("SPH-") {
            lastMessage = "不校验 Sapphire 官方许可证；Lantern 只识别本地 LAN- 许可证。"
            return false
        }
        guard Self.isValidLocalLicense(key) else {
            lastMessage = "许可证格式或校验位不正确。"
            return false
        }
        guard Self.writeLicense(key) else {
            lastMessage = "无法写入系统钥匙串。"
            return false
        }
        licenseKey = key
        lastMessage = "本地许可证已应用；Pro 状态仅作用于 Lantern。"
        return true
    }

    func removeLicense() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keychain.service,
            kSecAttrAccount as String: Keychain.account,
        ]
        SecItemDelete(query as CFDictionary)
        licenseKey = nil
        lastMessage = "本地许可证已移除。"
    }

    /// Deterministic local demo key derived from the account identity. It is
    /// not a purchasable license and grants nothing outside this app.
    func generateLocalTrialLicense() -> String {
        let seed = email.isEmpty ? displayName : email
        return Self.makeLicense(for: seed)
    }

    // MARK: Local license format

    /// LAN-XXXX-XXXX-XXXX-CCCC where CCCC is a SHA-256 checksum of the body.
    static func makeLicense(for identity: String) -> String {
        let seed = "lantern-local-license-v1:\(identity.lowercased())"
        let digest = SHA256.hash(data: Data(seed.utf8))
        let body = Array(digest).prefix(6).map { hexDigit($0) }.joined()
        let check = checksum(for: body)
        return "LAN-\(group(body, count: 4))-\(check)"
    }

    static func isValidLocalLicense(_ key: String) -> Bool {
        let parts = key.split(separator: "-").map(String.init)
        guard parts.count == 5, parts[0] == "LAN" else { return false }
        let body = parts[1] + parts[2] + parts[3]
        guard body.count == 12, Self.isHex(body) else { return false }
        guard parts[4].count == 4, Self.isHex(parts[4]) else { return false }
        return parts[4] == checksum(for: body)
    }

    private static func isHex(_ text: String) -> Bool {
        text.utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...70).contains(byte)
        }
    }

    private static func checksum(for body: String) -> String {
        let digest = SHA256.hash(data: Data(("lantern-check:\(body)").utf8))
        return Array(digest).prefix(2).map { hexDigit($0) }.joined()
    }

    private static func hexDigit(_ byte: UInt8) -> String {
        String(format: "%02X", byte)
    }

    private static func group(_ text: String, count: Int) -> String {
        var result: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            let end = text.index(index, offsetBy: count, limitedBy: text.endIndex) ?? text.endIndex
            result.append(String(text[index..<end]))
            index = end
        }
        return result.joined(separator: "-")
    }

    // MARK: Keychain

    private static func readLicense() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keychain.service,
            kSecAttrAccount as String: Keychain.account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { return nil }
        return key
    }

    private static func writeLicense(_ key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keychain.service,
            kSecAttrAccount as String: Keychain.account,
        ]
        SecItemDelete(query as CFDictionary)
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keychain.service,
            kSecAttrAccount as String: Keychain.account,
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
