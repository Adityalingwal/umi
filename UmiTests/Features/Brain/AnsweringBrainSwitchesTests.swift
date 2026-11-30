import Foundation
import Testing
@testable import Umi

struct AnsweringBrainSwitchesTests {
    @Test func bothAnsweringBrainsGetOnlyWebSearchAndPageReadingAndNoToolThatRunsACommandOrReachesAFile() throws {
        let claude = ClaudeSubscription.arguments
        func list(after switchName: String) -> Set<String>? {
            #expect(claude.count { $0 == switchName } == 1, "\(switchName) is given once")
            return claude.firstIndex(of: switchName).map { index in
                Set(claude[index + 1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
            }
        }
        let webTools: Set = ["WebSearch", "WebFetch"]

        let tools = try #require(list(after: "--tools"))
        #expect(!tools.isEmpty)
        #expect(tools.isSubset(of: webTools))
        #expect(try #require(list(after: "--allowedTools")).isSubset(of: webTools))
        #expect(list(after: "--setting-sources") == [])
        #expect(claude.contains("--strict-mcp-config"))
        let widening = [
            "--add-dir", "--allowed-tools", "--mcp-config", "--plugin-dir", "--plugin-url", "--agents", "--settings",
            "--permission-mode", "--dangerously-skip-permissions", "--allow-dangerously-skip-permissions",
            "--permission-prompt-tool"
        ]
        #expect(widening.allSatisfy { !claude.contains($0) })
        #expect(!claude.contains { $0.localizedCaseInsensitiveContains("bypassPermissions") })

        let codex = CodexArguments.answering(model: "test-model", catalogPath: "/tmp/umi-test/catalog.json")
        func values(after switchName: String) -> [String] {
            codex.indices.dropLast().filter { codex[$0] == switchName }.map { codex[$0 + 1] }
        }
        let settings = values(after: "-c")
        let disabled = Set(values(after: "--disable"))
        let commandAndFileFeatures: Set = [
            "shell_tool", "unified_exec", "shell_snapshot", "code_mode_host", "view_image", "computer_use",
            "browser_use", "browser_use_external", "in_app_browser", "in_app_local_automation", "apps", "plugins",
            "remote_plugin", "hooks", "multi_agent", "skill_mcp_dependency_install", "image_generation"
        ]

        #expect(settings.filter { $0.hasPrefix("web_search=") } == [#"web_search="live""#])
        #expect(settings.contains("mcp_servers={}"))
        #expect(commandAndFileFeatures.isSubset(of: disabled))
        #expect(!settings.contains { $0.replacing(" ", with: "").hasSuffix("=true") })
        #expect(!codex.contains("--enable"))
        #expect(!codex.contains { $0.contains("dangerously") || $0.contains("sandbox") || $0.contains("approval") })
    }
}
