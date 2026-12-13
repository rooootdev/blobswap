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
                hotd0g_grant_active = false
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
    private var hotd0g_grant_active = false
    private var library_grant_active = false

    @Published var carrier_path: String?
    @Published var request_carrier_setup = false

    @Published var show_respring = false
    @Published var poster_files: [URL] = []

    var valid: Bool {
        if hotd0g_grant_active { return true }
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
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &is_directory),
              is_directory.boolValue else {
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
        if valid && library_valid {
            print("(bs) using saved valid Containers and Library tokens")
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
        let needs_containers = !valid
        let needs_library = !library_valid

        let roots = [
            "/private/var/mobile/Containers",
            "/private/var/mobile/Library"
        ]

        for root in roots where (root == container_root && needs_containers) || (root == library_root && needs_library) {
            let granted = root.withCString { bs_grant($0) }
            guard granted else {
                print("(bs) failed to grant root: \(root)")
                token = "Failed to get token."
                return
            }
        }

        if needs_containers { hotd0g_grant_active = true }
        if needs_library { library_grant_active = true }

        if needs_containers {
            print("(bs) issuing token for: \(container_root)")
            if let result = "com.apple.app-sandbox.read-write".withCString({
                sandbox_extension_issue_file($0, container_root, 0)
            }) {
                defer { free(result) }
                token = String(cString: result)
                print("(bs) Containers token issued successfully")
            } else {
                print("(bs) direct Containers token unavailable; retaining hotd0g grant")
                token = "Granted via hotd0g"
            }
        }

        if needs_library {
            print("(bs) issuing token for: \(library_root)")
            if let result = "com.apple.app-sandbox.read-write".withCString({
                sandbox_extension_issue_file($0, library_root, 0)
            }) {
                defer { free(result) }
                library_token = String(cString: result)
                print("(bs) Library token issued successfully")
            } else {
                print("(bs) direct Library token unavailable; retaining hotd0g grant")
                library_token = "Granted via hotd0g"
            }
        }
    }

    func respring() {
        show_respring = true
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
