//
//  poster.swift
//  mond
//
//  Created by ruter on 11.08.26.
//

import Foundation
import ZIPFoundation

enum pb_error: LocalizedError {
    case container_404
    case not_zip(URL)
    case invalid_archive(URL, String)
    case no_descriptors(URL)
    case access_denied(String)

    nonisolated var errorDescription: String? {
        switch self {
        case .container_404:
            return "could not find the pb container."
        case .not_zip(let url):
            return "\(url.lastPathComponent) is not a valid tendies/zip archive."
        case .invalid_archive(let url, let reason):
            return "\(url.lastPathComponent) is an invalid tendies/zip archive: \(reason)"
        case .no_descriptors(let url):
            return "no descriptors found in \(url.lastPathComponent)."
        case .access_denied(let path):
            return "failed to gain write access to \(path)."
        }
    }
}

enum pb {
    static let collections_ext = "com.apple.WallpaperKit.CollectionsPoster"
    static let photos_ext = "com.apple.PhotosUIPrivate.PhotosPosterProvider"
    static let mercury_ext = "com.apple.MercuryPoster"
    static let ext_version = "61"
    static let container_roots = [
        "/private/var/mobile/Containers/Data/Application",
        "/private/var/mobile/Containers/Data/InternalDaemon",
        "/private/var/mobile/Containers/Data/PluginKitPlugin",
    ]

    static func poster_extensions_root(container: URL) -> URL {
        container
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("PRBPosterExtensionDataStore")
            .appendingPathComponent(ext_version)
            .appendingPathComponent("Extensions")
    }

    static func find_pb_container() throws -> URL {
        print("(pb) starting container lookup")

        for root in container_roots {
            let root_url = URL(fileURLWithPath: root, isDirectory: true)
            guard let children = try? fm.contentsOfDirectory(
                at: root_url,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            ) else { continue }

            for child_url in children {
                guard (try? child_url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                    continue
                }

                let extensions = poster_extensions_root(container: child_url)
                var is_directory = ObjCBool(false)
                if fm.fileExists(atPath: extensions.path, isDirectory: &is_directory), is_directory.boolValue {
                    print("(pb) found pb container: \(child_url.lastPathComponent)")
                    return child_url
                }
            }
        }

        throw pb_error.container_404
    }

    static func descriptors_url(container: URL, ext: String) -> URL {
        poster_extensions_root(container: container)
            .appendingPathComponent(ext)
            .appendingPathComponent("descriptors")
    }

    static func apply(at urls: [URL]) throws -> Int {
        let container = try find_pb_container()
        var written = 0
        
        for url in urls {
            let unzip_dir = try unzip(url)
            defer { try? fm.removeItem(at: unzip_dir) }

            let descriptors = try find_descriptors(in: unzip_dir)
            guard !descriptors.isEmpty else { throw pb_error.no_descriptors(url) }

            for (ext, folders) in descriptors {
                for folder in folders {
                    guard folder.lastPathComponent != "__MACOSX" else {
                        continue
                    }
                    
                    // i didnt know this was a thing lol
                    if ext != mercury_ext {
                        randomize_id(in: folder)
                    }
                    
                    try write_descriptor(at: folder, container: container, ext: ext)
                    written += 1
                }
            }
        }
        
        return written
    }

    static func reset() throws {
        let container = try find_pb_container()
        let root = poster_extensions_root(container: container)

        guard fm.fileExists(atPath: root.path) else { return }

        for ext in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] {
            let desc_path = root.appendingPathComponent(ext).appendingPathComponent("descriptors")
            guard fm.fileExists(atPath: desc_path.path) else { continue }

            for item in (try? fm.contentsOfDirectory(atPath: desc_path.path)) ?? [] {
                try? fm.removeItem(at: desc_path.appendingPathComponent(item))
            }
        }
    }

    private static func unzip(_ url: URL) throws -> URL {
        guard let data = try? Data(contentsOf: url), data.count >= 4, data[0] == 0x50, data[1] == 0x4B else {
            throw pb_error.not_zip(url)
        }

        print("(pb) validating archive: \(url.lastPathComponent) (\(data.count) bytes)")
        do {
            _ = try Archive(url: url, accessMode: .read)
        } catch {
            print("(pb) archive validation failed: \(url.lastPathComponent): \(error)")
            throw pb_error.invalid_archive(url, String(describing: error))
        }
        
        let dest = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        try fm.unzipItem(at: url, to: dest)
        
        return dest
    }

    private static func find_descriptors(in root: URL) throws -> [String: [URL]] {
        var result: [String: [URL]] = [:]

        let top = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [])

        if let container = top.first(where: { $0.lastPathComponent.lowercased() == "container" }) {
            let ext_dir = poster_extensions_root(container: container)

            if fm.fileExists(atPath: ext_dir.path) {
                for ext in try fm.contentsOfDirectory(at: ext_dir, includingPropertiesForKeys: nil, options: []) {
                    let d = ext.appendingPathComponent("descriptors")
                    if fm.fileExists(atPath: d.path) {
                        result[ext.lastPathComponent, default: []].append(contentsOf: descriptor_folders(in: d))
                    }
                }

                return result
            }
        }

        for dir in top {
            switch dir.lastPathComponent.lowercased() {
                case "video-descriptor", "video-descriptors":
                    result[photos_ext, default: []].append(contentsOf: descriptor_folders(in: dir))
                case "mercury", "mercury-descriptor", "mercury-descriptors":
                    result[mercury_ext, default: []].append(contentsOf: descriptor_folders(in: dir))
                case "descriptor", "descriptors", "ordered-descriptor", "ordered-descriptors":
                    result[collections_ext, default: []].append(contentsOf: descriptor_folders(in: dir))
                default:
                    continue
            }
        }

        if !result.isEmpty {
            return result
        }

        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let dir as URL in enumerator {
                guard dir.lastPathComponent != "__MACOSX",
                      (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }

                if is_descriptor_container(dir) {
                    let ext = poster_extension(for: dir)
                    result[ext, default: []].append(contentsOf: descriptor_folders(in: dir))
                    enumerator.skipDescendants()
                } else if is_descriptor(dir) {
                    let ext = poster_extension(for: dir)
                    result[ext, default: []].append(dir)
                }
            }
        }

        return result
    }

    private static func descriptor_folders(in dir: URL) -> [URL] {
        guard let children = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) else {
            return []
        }

        return children.filter { $0.lastPathComponent != "__MACOSX" }
    }

    private static func is_descriptor_container(_ dir: URL) -> Bool {
        switch dir.lastPathComponent.lowercased() {
            case "descriptor", "descriptors", "ordered-descriptor", "ordered-descriptors",
                 "video-descriptor", "video-descriptors",
                 "mercury", "mercury-descriptor", "mercury-descriptors":
                return true
            default:
                return false
        }
    }

    private static func is_descriptor(_ dir: URL) -> Bool {
        guard let children = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) else {
            return false
        }

        return children.contains {
            $0.lastPathComponent == "com.apple.posterkit.provider.descriptor.identifier"
        }
    }

    private static func poster_extension(for dir: URL) -> String {
        let name = dir.lastPathComponent.lowercased()
        if name.hasPrefix("video") {
            return photos_ext
        }
        
        if name.hasPrefix("mercury") {
            return mercury_ext
        }
        
        return collections_ext
    }

    private static func write_descriptor(at src: URL, container: URL, ext: String) throws {
        let dest_dir = descriptors_url(container: container, ext: ext)
        try ensure_directory(at: dest_dir.path)

        let name = ext == mercury_ext ? src.lastPathComponent : UUID().uuidString
        let dest_url = dest_dir.appendingPathComponent(name)
        if fm.fileExists(atPath: dest_url.path) {
            try? fm.removeItem(at: dest_url)
        }
        
        try fm.copyItem(at: src, to: dest_url)
    }

    static func ensure_directory(at path: String) throws {
        if fm.fileExists(atPath: path) {
            return
        }

        do {
            try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
        } catch {
            throw pb_error.access_denied(path)
        }
    }

    private static func randomize_id(in url: URL) {
        let id = Int.random(in: 9999...99999)
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return
        }
        
        for case let file as URL in enumerator {
            switch file.lastPathComponent {
                case "com.apple.posterkit.provider.descriptor.identifier":
                    try? String(id).data(using: .utf8)?.write(to: file)
                case "com.apple.posterkit.provider.contents.userInfo":
                    set_plist_val(key: "wallpaperRepresentingIdentifier", value: id, at: file)
                case "Wallpaper.plist":
                    set_plist_val(key: "identifier", value: id, at: file)
                default:
                    break
            }
        }
    }

    private static func set_plist_val(key: String, value: Any, at file: URL) {
        guard let data = fm.contents(atPath: file.path), var plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return
        }
        
        plist[key] = value
        
        guard let updated = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else {
            return
        }
        
        try? updated.write(to: file)
    }
}
