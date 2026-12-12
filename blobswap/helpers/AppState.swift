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
        didSet { UserDefaults.standard.set(token, forKey: "token") }
    }

    @Published var path = "/private/var/mobile/Containers/"

    @Published var hide_token: Bool {
        didSet { UserDefaults.standard.set(hide_token, forKey: "hide_token") }
    }

    @Published var auto_token: Bool {
        didSet { UserDefaults.standard.set(auto_token, forKey: "auto_token") }
    }

    @Published var show_respring = false
    @Published var poster_files: [URL] = []

    var valid: Bool {
        (sandbox_extension_consume(token) ?? -1) >= 0
    }

    private init() {
        token = UserDefaults.standard.string(forKey: "token") ?? ""
        hide_token = UserDefaults.standard.bool(forKey: "hide_token")
        auto_token = UserDefaults.standard.object(forKey: "auto_token") as? Bool ?? true
    }

    func issue_token() {
        path.withCString { bs_grant($0) }

        print("(bs) issuing token for: \(path)")
        guard let result = "com.apple.app-sandbox.read-write".withCString({
            sandbox_extension_issue_file($0, path, 0)
        }) else {
            print("(bs) failed to issue token")
            token = "Failed to get token."
            return
        }

        defer { free(result) }
        token = String(cString: result)
        print("(bs) token issued successfully")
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
