import Foundation

public struct Cleanup {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "bmp"]

    @discardableResult
    public static func cleanOld(directory: URL, ttlMinutes: Int) -> Int {
        guard ttlMinutes > 0 else { return 0 }
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return 0 }

        let cutoff = Date().addingTimeInterval(-Double(ttlMinutes) * 60)
        var deleted = 0

        for file in files {
            guard imageExtensions.contains(file.pathExtension.lowercased()) else { continue }
            guard let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey]),
                  let modified = attrs.contentModificationDate,
                  modified < cutoff else { continue }
            try? fm.removeItem(at: file)
            deleted += 1
        }
        return deleted
    }
}
