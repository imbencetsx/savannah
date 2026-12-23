import AppKit
import SwiftUI

/// The command lives in the signed app. The link follows in-place updates.
struct SavannahAgentTools: View {
    @State private var message: String?

    private var link: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/savannah")
    }

    var body: some View {
        if let command = Bundle.main.url(forResource: "savannah", withExtension: nil, subdirectory: "CLI") {
            Rule()
            Line("Command line and MCP", message ?? "Install the savannah command, then run savannah mcp install to connect Claude Code, Codex and Cursor. Requires Python 3.9 or later.") {
                HStack {
                    Pill("Install CLI") { install(command) }
                    Pill("Copy MCP Config") { copyConfig(command) }
                }
            }
        }
    }

    private func install(_ command: URL) {
        let files = FileManager.default
        do {
            try files.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? files.destinationOfSymbolicLink(atPath: link.path)) != command.path {
                // Creation fails safely if someone else's command already exists.
                try files.createSymbolicLink(at: link, withDestinationURL: command)
            }
            message = "Installed. Next, run ~/.local/bin/savannah mcp install in Terminal."
        } catch {
            message = "Couldn’t install ~/.local/bin/savannah. \(error.localizedDescription)"
        }
    }

    private func copyConfig(_ command: URL) {
        let config = ["mcpServers": ["savannah": ["command": command.path, "args": ["mcp"]] as [String: Any]]]
        guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .withoutEscapingSlashes]) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        message = board.setString(String(decoding: data, as: UTF8.self), forType: .string)
            ? "Copied the MCP server configuration." : "Couldn’t copy the configuration."
    }
}
