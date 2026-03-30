import ArgumentParser
import Foundation

@main
struct H2TSnap: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "h2t-snap",
        abstract: "Screenshot & interact utility for AI agents (macOS)",
        version: "0.1.0",
        subcommands: []
    )
}
