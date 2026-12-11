import Foundation

/// The Fractions this program lives inside of, and the way to ask it things.
///
/// `fractions-mcp` sits next to the app's own executable, so the app is found by looking
/// around: no path or name is assumed, and a second copy of the app gets asked by the
/// `fractions-mcp` inside that copy.
struct AppLink {
    /// Nil if this program isn't inside an app at all.
    let bundleIdentifier: String?
    /// The app's version.
    let version: String
    /// Where this program is.
    let executablePath: String

    /// An answer is text: a list of windows at most.
    private static let longestAnswer = 4 << 20
    /// Placing a window takes a moment, and a hung app is waited for for another; not this long.
    private static let secondsToWait = 20

    static func enclosing() -> AppLink {
        let executable = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
        // Fractions.app/Contents/MacOS/fractions-mcp
        let contents = executable.deletingLastPathComponent().deletingLastPathComponent()
        let info = NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist"))
        let isApp = info?["CFBundlePackageType"] as? String == "APPL"
        return AppLink(
            bundleIdentifier: isApp ? info?["CFBundleIdentifier"] as? String : nil,
            version: info?["CFBundleShortVersionString"] as? String ?? "1.0",
            executablePath: executable.path
        )
    }

    /// Has the app carry out a tool call. What comes back is the call's result as MCP has
    /// it — also when the app can't be asked: that's then an error the model gets to read.
    func call(_ name: String, arguments: [String: Any]) -> [String: Any] {
        guard let bundleIdentifier else {
            return Self.failure("fractions-mcp has to be the one inside Fractions.app to reach the app, and this copy is at \(executablePath).")
        }
        guard let app = Self.connect(to: MCPChannel.socketPath(forBundle: bundleIdentifier)) else {
            return Self.failure("Fractions isn't running. Ask the user to open it — it's an app that lives in the menu bar — and try again.")
        }
        defer { close(app) }
        MCPChannel.prepare(app, timeout: Self.secondsToWait)

        let question: [String: Any] = ["name": name, "arguments": arguments]
        guard var line = try? JSONSerialization.data(withJSONObject: question) else {
            return Self.failure("The arguments of this call couldn't be passed on to Fractions.")
        }
        line.append(0x0A)
        guard MCPChannel.send(line, over: app),
              let answer = MCPChannel.receive(from: app, line: false, limit: Self.longestAnswer),
              let result = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any],
              result["content"] is [Any] else {
            return Self.failure("Fractions is running but didn't answer. If it stays that way, quitting and reopening Fractions should fix it.")
        }
        return result
    }

    /// A socket connected to the app, if it's running. From outside, an app that's taking as
    /// many calls as it can hold looks the same as a socket that an app which didn't quit
    /// properly left behind: both refuse. So a refusal is tried again for a moment before
    /// it's taken to mean that nobody's there.
    private static func connect(to path: String) -> Int32? {
        for _ in 0..<16 {
            switch MCPChannel.reach(path) {
            case .connected(let descriptor): return descriptor
            case .absent: return nil
            case .refused: usleep(20_000)
            }
        }
        return nil
    }

    private static func failure(_ message: String) -> [String: Any] {
        ["content": [["type": "text", "text": message]], "isError": true]
    }
}
