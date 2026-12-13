//
//  AppState.swift
//  blobswap
//
//  Created by ruter on 12.12.26.
//

import SwiftUI
import Combine

enum AppPaths {
    static var backups: String {
        let url = backups_url
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        return url.path
    }

    private static var backups_url: URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return baseURL.appendingPathComponent("backups", isDirectory: true)
    }

    static var tendies: String {
        let url = tendies_url
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        return url.path
    }

    private static var tendies_url: URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return baseURL.appendingPathComponent("tendies", isDirectory: true)
    }
}

final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var token: String {
        didSet {
            token_handle = -1
            if token.isEmpty || token == "Failed to get token." {
                bs_grant_on = false
            }
            UserDefaults.standard.set(token, forKey: "token")
        }
    }

    @Published var library_token: String {
        didSet {
            library_token_handle = -1
            if library_token.isEmpty || library_token == "Failed to get token." {
                library_grant_active = false
            }
            UserDefaults.standard.set(library_token, forKey: "library_token")
        }
    }

    private var token_handle: Int64 = -1
    private var library_token_handle: Int64 = -1
    private var bs_grant_on = false
    private var library_grant_active = false

    @Published var carrier_path: String?
    @Published var request_carrier_setup = false

    @Published var show_respring = false
    @Published var poster_files: [URL] = []
    @Published var library_tweak_status = ""

    private static let nano_registry_path = "/private/var/mobile/Library/Preferences/com.apple.NanoRegistry.plist"
    private static let screen_time_path = "/private/var/mobile/Library/Preferences/ScreenTimeAgent.plist"

    var valid: Bool {
        if bs_grant_on { return true }
        if token_handle >= 0 { return true }
        if token.isEmpty || token == "Failed to get token." || token == "Granted via hotd0g" { return false }
        token_handle = sandbox_extension_consume(token)
        return token_handle >= 0
    }

    var library_valid: Bool {
        if library_grant_active { return true }
        if library_token_handle >= 0 { return true }
        if library_token.isEmpty || library_token == "Failed to get token." || library_token == "Granted via hotd0g" { return false }
        library_token_handle = sandbox_extension_consume(library_token)
        return library_token_handle >= 0
    }

    var library_tweaks_supported: Bool {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return major < 16 || major >= 19
    }

    var token_access_valid: Bool {
        valid && (!library_tweaks_supported || library_valid)
    }

    private init() {
        token = UserDefaults.standard.string(forKey: "token") ?? ""
        library_token = UserDefaults.standard.string(forKey: "library_token") ?? ""
        carrier_path = nil
        if let encoded = UserDefaults.standard.data(forKey: "carrier_bm") {
            var stale = false
            if let url = try? URL(
                resolvingBookmarkData: encoded,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ), !stale {
                _ = url.startAccessingSecurityScopedResource()
                carrier_path = url.path
                bs_set_carrier(encoded)
            }
        }
    }

    func set_carrier(url: URL) {
        var is_directory = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &is_directory), is_directory.boolValue else {
            print("(bs) selected carrier is not a directory: \(url.path)")
            return
        }

        guard url.startAccessingSecurityScopedResource() else { return }
        do {
            let bookmark = try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: "carrier_bm")
            carrier_path = url.path
            bs_set_carrier(bookmark)
            request_carrier_setup = false
        } catch {
            url.stopAccessingSecurityScopedResource()
            print("(bs) failed to save local carrier: \(error.localizedDescription)")
        }
    }

    func clear_carrier() {
        UserDefaults.standard.removeObject(forKey: "carrier_bm")
        carrier_path = nil
        bs_set_carrier(nil)
    }

    func issue_token() {
        let needs_containers = !valid
        let needs_library = library_tweaks_supported && !library_valid
        if !needs_containers && !needs_library {
            print("(bs) using saved valid tokens")
            return
        }

        if carrier_path == nil {
            token = "Failed to get token."
            request_carrier_setup = true
            print("(bs) requesting local carrier setup...")
            return
        }

        let container_root = "/private/var/mobile/Containers"
        let library_root = "/private/var/mobile/Library"

        if needs_containers {
            if container_root.withCString({ bs_grant($0) }) {
                bs_grant_on = true
                print("(bs) issuing token for: \(container_root)")
                if let result = "com.apple.app-sandbox.read-write".withCString({
                    sandbox_extension_issue_file($0, container_root, 0)
                }) {
                    defer { free(result) }
                    token = String(cString: result)
                    print("(bs) Containers token issued successfully")
                } else {
                    token = "Granted via hotd0g"
                }
            } else {
                print("(bs) Containers grant failed")
                token = "Failed to get token."
            }
        }

        if needs_library {
            if library_root.withCString({ bs_grant($0) }) {
                library_grant_active = true
                print("(bs) issuing token for: \(library_root)")
                if let result = "com.apple.app-sandbox.read-write".withCString({
                    sandbox_extension_issue_file($0, library_root, 0)
                }) {
                    defer { free(result) }
                    library_token = String(cString: result)
                    print("(bs) Library token issued successfully")
                } else {
                    library_token = "Granted via hotd0g"
                }
            } else {
                print("(bs) Library grant failed; Containers access remains available")
                library_token = "Failed to get token."
            }
        }
    }

    func respring() {
        show_respring = true
    }

    @discardableResult
    func apply_watchos_compatibility() -> String? {
        guard library_tweaks_supported else {
            let error = "Library tweaks are unavailable on iOS 16–18."
            library_tweak_status = error
            return error
        }
        let url = URL(fileURLWithPath: Self.nano_registry_path)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            let error = "Could not read NanoRegistry.plist."
            library_tweak_status = error
            return error
        }

        var format = PropertyListSerialization.PropertyListFormat.binary
        guard var plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: &format) as? [String: Any] else {
            let error = "NanoRegistry.plist is not a valid property list."
            library_tweak_status = error
            return error
        }

        plist["IOS_PAIRING_EOL_MIN_PAIRING_COMPATIBILITY_VERSION_CHIPIDS"] = ""
        plist["maxPairingCompatibilityVersion"] = 37
        plist["lastRestoreIdentifier"] = "CD97EEB8-BCD2-486B-BC13-C384E6B916C4"
        plist["minPairingCompatibilityVersionWithChipID"] = 1
        plist["lastRestoreIdentifier_state"] = 0
        plist["AdvertisingIdentifierSeed"] = "85E70251-1960-4DA0-A321-B68AC118FAB5"
        plist["minPairingCompatibilityVersion"] = 1

        guard let updated = try? PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0) else {
            let error = "Could not serialize NanoRegistry.plist."
            library_tweak_status = error
            return error
        }

        do {
            try updated.write(to: url, options: .atomic)
            library_tweak_status = "WatchOS compatibility applied."
            print("(bs) WatchOS compatibility applied")
            
            return nil
        } catch {
            let message = "Failed to write NanoRegistry.plist: \(error.localizedDescription)"
            library_tweak_status = message
            
            return message
        }
    }

    @discardableResult
    func clear_screen_time_agent() -> String? {
        guard library_tweaks_supported else {
            let error = "Library tweaks are unavailable on iOS 16–18."
            library_tweak_status = error
            return error
        }
        
        let url = URL(fileURLWithPath: Self.screen_time_path)
        do {
            try Data().write(to: url, options: .atomic)
            library_tweak_status = "ScreenTimeAgent.plist cleared."
            print("(bs) ScreenTimeAgent.plist cleared")
            
            return nil
        } catch {
            let message = "Failed to clear ScreenTimeAgent.plist: \(error.localizedDescription)"
            library_tweak_status = message
            
            return message
        }
    }

    func append_poster_file(_ url: URL) {
        guard is_pb_archive(url) else {
            print("(pb) ignoring unsupported file: \(url.lastPathComponent)")
            return
        }

        if poster_files.contains(url) {
            return
        }

        _ = url.startAccessingSecurityScopedResource()
        poster_files.append(url)
    }

    func remove_poster_files(at offsets: IndexSet) {
        for index in offsets {
            poster_files[index].stopAccessingSecurityScopedResource()
        }

        poster_files.remove(atOffsets: offsets)
    }

    func clear_pb_files() {
        for url in poster_files {
            url.stopAccessingSecurityScopedResource()
        }

        poster_files.removeAll()
    }
}

func is_pb_archive(_ url: URL) -> Bool {
    switch url.pathExtension.lowercased() {
    case "tendies", "zip":
        return true
    default:
        return false
    }
}
