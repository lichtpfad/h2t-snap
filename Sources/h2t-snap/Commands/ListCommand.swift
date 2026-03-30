import ArgumentParser
import Foundation

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list", abstract: "List visible windows"
    )

    @Option(name: .long, help: "Filter by title/owner substring")
    var filter: String?

    func run() throws {
        let windows = WindowManager.list(filter: filter)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(windows)
        print(String(data: data, encoding: .utf8)!)
    }
}
