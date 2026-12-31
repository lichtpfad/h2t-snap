import Foundation

public struct Cleanup {
    /// Deletes this program's own old screenshots: regular files named `snap_*.png`, as
    /// `Capturer` names them. Other files in the folder stay, also a `-o` file saved there and
    /// a folder whose name ends in `.png`. A file that is gone or cannot be deleted is skipped.
    @discardableResult
    public static func cleanOld(directory: URL, ttlMinutes: Int) -> Int {
        guard ttlMinutes > 0 else { return 0 }
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey]
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else {
            return 0
        }

        let cutoff = Date().addingTimeInterval(-Double(ttlMinutes) * 60)
        var deleted = 0

        for file in files where isOwnScreenshot(file.lastPathComponent) {
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let modified = values.contentModificationDate,
                  modified < cutoff else { continue }
            if (try? fm.removeItem(at: file)) != nil { deleted += 1 }
        }
        return deleted
    }

    static func isOwnScreenshot(_ name: String) -> Bool {
        name.hasPrefix("snap_") && name.hasSuffix(".png")
    }
}
