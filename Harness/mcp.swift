// The MCP checks. The harness stands in for the app — it listens where the app would, and
// answers with the app's own code — and a client here starts `fractions-mcp` and calls its
// tools as an agent would. Windows are placed for real, through the whole chain: client,
// server, socket, app.
//
// Every call that places anything names one of the test's own transparent windows. The one
// thing an agent does that isn't done here is to place "the window in front", which is the
// user's: what that call would come to is worked out, and nothing is moved.
import AppKit

func check(_ label: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
    checks += 1
    guard !passed else { return }
    failures += 1
    let detail = detail()
    print("FAIL \(label)\(detail.isEmpty ? "" : ": \(detail)")")
}

/// As little of an MCP client as it takes: it starts the server and sends it requests.
final class MCPClient {
    private let process = Process()
    private let toServer = Pipe()
    private let fromServer = Pipe()
    private var buffer = Data()
    private var lastID = 0

    init(_ path: String) {
        process.executableURL = URL(fileURLWithPath: path)
        process.standardInput = toServer
        process.standardOutput = fromServer
        process.standardError = FileHandle.nullDevice
        try! process.run()
    }

    /// Closes the server's input, which is how a client says it's done, and waits for it to go.
    func stop() -> Int32 {
        try? toServer.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @discardableResult
    func send(_ method: String, _ parameters: [String: Any] = [:]) -> Int {
        lastID += 1
        let message: [String: Any] = ["jsonrpc": "2.0", "id": lastID, "method": method, "params": parameters]
        var line = try! JSONSerialization.data(withJSONObject: message)
        line.append(0x0A)
        toServer.fileHandleForWriting.write(line)
        return lastID
    }

    /// The next message from the server.
    func receive() -> [String: Any] {
        while true {
            if let end = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[..<end])
                buffer = Data(buffer[(end + 1)...])
                return (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] ?? [:]
            }
            let more = fromServer.fileHandleForReading.availableData
            guard !more.isEmpty else { print("FAILED: the MCP server went away"); exit(2) }
            buffer.append(more)
        }
    }

    func request(_ method: String, _ parameters: [String: Any] = [:]) -> [String: Any] {
        let id = send(method, parameters)
        while true {
            let message = receive()
            if message["id"] as? Int == id { return message }
        }
    }

    /// Calls a tool the protocol's earlier way, and returns its result's text.
    func call(_ name: String, _ arguments: [String: Any] = [:]) -> (text: String, isError: Bool) {
        Self.outcome(of: request("tools/call", ["name": name, "arguments": arguments]))
    }

    static func outcome(of response: [String: Any]) -> (text: String, isError: Bool) {
        guard let result = response["result"] as? [String: Any], let content = result["content"] as? [[String: Any]] else {
            return ("not a result: \(response)", true)
        }
        return (content.compactMap { $0["text"] as? String }.joined(separator: "\n"), result["isError"] as? Bool ?? false)
    }
}

func mcpTests() {
    guard Accessibility.isTrusted else { print("not trusted for accessibility"); exit(2) }
    guard arguments.count > 3 else { print("usage: harness mcp <target> <fractions-mcp>"); exit(64) }

    let settings = AppSettings(defaults: defaults)
    let manager = WindowManager(settings: settings)
    manager.givesFeedback = false
    let tools = MCPTools(settings: settings, manager: manager)
    let path = MCPChannel.socketPath(forBundle: suite)
    let socket = MCPSocket(path: path) { tools.answer($0) }
    socket.open()
    guard socket.isOpen else { print("couldn't listen at \(path)"); exit(2) }

    let displays = Displays.all
    let (normalProcess, normal) = spawn("normal")
    let (wideProcess, wide) = spawn("wide")
    let (fixedProcess, fixed) = spawn("fixed")
    guard let number = normal.number.map(Int.init), let wideNumber = wide.number.map(Int.init), let fixedNumber = fixed.number.map(Int.init) else {
        print("the test windows have no numbers"); exit(2)
    }
    let label = "window \(number), target \"Fractions test window (normal)\""
    // The user's own window, to see at the end that it is where it was.
    let frontName = NSWorkspace.shared.frontmostApplication?.localizedName
    let usersWindow = AXWindow.focused()
    let usersFrame = usersWindow?.frame

    DispatchQueue.main.asyncAfter(deadline: .now() + 100) { print("FAILED: timed out"); exit(2) }

    // From here on the main thread is the app's — it's where windows get moved — and the
    // agent's side runs beside it.
    DispatchQueue.global().async {
        func onMain(_ work: () -> Void) { DispatchQueue.main.sync(execute: work) }
        let client = MCPClient(arguments[3])
        func place(_ arguments: [String: Any]) -> (text: String, isError: Bool) { client.call("place_window", arguments) }
        func listing() -> [String] {
            let list = client.call("list_windows")
            check("list_windows answers", !list.isError)
            return list.text.components(separatedBy: "\n")
        }
        func line(of number: Int, in lines: [String]) -> String {
            lines.first { $0.hasPrefix("- window \(number), ") } ?? "(not listed)"
        }

        // The handshake, the earlier way.
        let hello = client.request("initialize", ["protocolVersion": "2025-11-25", "capabilities": [String: Any](), "clientInfo": ["name": "harness", "version": "0"]])
        let server = ((hello["result"] as? [String: Any])?["serverInfo"] as? [String: Any])?["name"] as? String
        check("initialize", server == "fractions", "\(hello)")
        let offered = ((client.request("tools/list")["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        check("tools/list", offered == ["list_windows", "place_window"], "\(offered)")

        // What there is.
        let lines = listing()
        for (index, display) in displays.enumerated() {
            let start = "\(index + 1). \"\(display.name)\": \(Int(display.area.width)) × \(Int(display.area.height)) points for windows"
            check("list: display \(index + 1)", lines.contains { $0.hasPrefix(start) && $0.hasSuffix("divided into \(settings.division(for: display)) columns") }, start)
        }
        check("list: the test window", line(of: number, in: lines).hasPrefix("- \(label): display "), line(of: number, in: lines))
        check("list: placed freely", line(of: number, in: lines).contains(", placed freely: 640 × "), line(of: number, in: lines))
        check("list: the other test windows", line(of: wideNumber, in: lines).contains("(wide)") && line(of: fixedNumber, in: lines).contains("(fixed)"))
        let inFront = lines.filter { $0.hasSuffix(" — the window in front") }
        check("list: one window in front, of the app in front", inFront.count == 1 && frontName.map { inFront[0].contains(", \($0)") } == true, "\(inFront.count) marked")
        print("list_windows: \(lines.filter { $0.hasPrefix("- ") }.count) windows, 3 of them the test's; in front: \(frontName ?? "-")")

        // Every run of columns there is, on every display.
        for (index, display) in displays.enumerated() {
            let area = display.area
            let name = display.name
            for columns in 1...6 {
                for first in 1...columns {
                    for last in first...columns {
                        var arguments: [String: Any] = ["window": number, "display": "\(index + 1)", "columns": columns, "first": first]
                        if last != first { arguments["last"] = last }
                        let result = place(arguments)
                        expect("\(name): \(first)–\(last) of \(columns)", normal, Geometry.frame(Span(first - 1, last - 1, of: columns), in: area))
                        check("\(name): \(first)–\(last) of \(columns) is told", !result.isError && result.text.hasPrefix("Placed \(label) on display \(index + 1) \"\(name)\": "), result.text)
                    }
                }
            }
            for (rows, band) in [("top", Band.top), ("bottom", Band.bottom)] {
                for columns in 1...3 {
                    for first in 1...columns {
                        let result = place(["window": number, "display": "\(index + 1)", "columns": columns, "first": first, "rows": rows])
                        expect("\(name): \(rows) of \(first) of \(columns)", normal, Geometry.frame(.column(first - 1, of: columns), band, in: area))
                        check("\(name): \(rows) of \(first) of \(columns) is told", !result.isError && result.text.contains(", \(rows) half — "), result.text)
                    }
                }
            }

            // What a place is called, going and coming back.
            let twoThirds = place(["window": number, "display": name, "columns": 3, "first": 2, "last": 3])
            let frame = Geometry.frame(Span(1, 2, of: 3), in: area)
            expect("\(name): by the display's name", normal, frame)
            check("\(name): the answer in full", twoThirds.text == "Placed \(label) on display \(index + 1) \"\(name)\": columns 2–3 of 3, full height — \(Int(frame.width)) × \(Int(normal.frame?.height ?? 0)) points.", twoThirds.text)
            for (arguments, words) in [
                (["columns": 4, "first": 2, "last": 3], "columns 2–3 of 4, full height"),
                (["columns": 4, "first": 3, "last": 4], "column 2 of 2, full height"),
                (["columns": 6, "first": 1, "last": 2], "column 1 of 3, full height"),
                (["columns": 2, "first": 2, "rows": "top"], "column 2 of 2, top half"),
                (["columns": 5, "first": 5, "rows": "bottom"], "column 5 of 5, bottom half"),
                (["columns": 1, "first": 1], "the whole width, full height"),
            ] as [([String: Any], String)] {
                _ = place(arguments.merging(["window": number, "display": index + 1]) { a, _ in a })
                let read = line(of: number, in: listing())
                check("\(name): reads back as \(words)", read == "- \(label): display \(index + 1), \(words)", read)
            }
        }

        // Left unsaid, the display is the one the window is on, or the one the user chose.
        if displays.count > 1 {
            let a = displays[0], b = displays[1]
            _ = place(["window": number, "display": "2", "columns": 2, "first": 1])
            _ = place(["window": number, "columns": 3, "first": 3])
            expect("no display said: it stays on its own", normal, Geometry.frame(.column(2, of: 3), in: b.area))
            onMain { settings.setTarget(a) }
            _ = place(["window": number, "columns": 3, "first": 1])
            expect("no display said: it goes to the chosen one", normal, Geometry.frame(.column(0, of: 3), in: a.area))
            check("list: the chosen display", listing().contains("The user has chosen display 1 to place windows on: a window placed without `display` goes there."))
            _ = place(["window": number, "display": "2", "columns": 2, "first": 2])
            expect("a display said wins over the chosen one", normal, Geometry.frame(.column(1, of: 2), in: b.area))
            onMain { settings.setTarget(nil) }
        }

        // Left unsaid, the columns are the user's own.
        let home = displays[0]
        onMain { settings.setDivision(5, for: home) }
        _ = place(["window": number, "display": "1", "first": 2])
        expect("no columns said: the user's five", normal, Geometry.frame(.column(1, of: 5), in: home.area))
        _ = place(["window": number, "display": "1", "first": 3, "last": 5])
        expect("no columns said: a run of the user's five", normal, Geometry.frame(Span(2, 4, of: 5), in: home.area))
        let sixth = place(["window": number, "display": "1", "first": 6])
        check("no columns said: a column the user doesn't have", sixth.isError && sixth.text.hasPrefix("With 5 columns (the number the user has display 1 divided into, since `columns` was left out)"), sixth.text)
        check("list: the user's five", listing().contains { $0.hasPrefix("1. ") && $0.hasSuffix("divided into 5 columns") })

        // Numbers however a client writes them.
        _ = place(["window": "\(number)", "display": 1, "columns": "2", "first": 1.0])
        expect("numbers as text and with a decimal point", normal, Geometry.frame(.column(0, of: 2), in: home.area))

        // By app and by title.
        let byTitle = place(["app": "target", "title": "(WIDE)", "display": "1", "columns": 1, "first": 1])
        expect("by app and title", wide, home.area)
        check("by app and title is told", !byTitle.isError && byTitle.text.contains("\"Fractions test window (wide)\""), byTitle.text)
        let fixedSize = fixed.frame?.size ?? .zero
        let alone = place(["title": "fractions test window (fixed)", "display": "1", "columns": 2, "first": 2])
        let half = Geometry.frame(.column(1, of: 2), in: home.area)
        expect("by title alone, a window of a fixed size", fixed, CGRect(origin: half.origin, size: fixedSize))
        check("a window of a fixed size is told", !alone.isError && alone.text.hasPrefix("Moved window \(fixedNumber), target \"Fractions test window (fixed)\" to display 1")
            && alone.text.contains("but it didn't take column 2 of 2, full height exactly") && alone.text.contains("It's now placed freely: \(Int(fixedSize.width)) × \(Int(fixedSize.height)) points"), alone.text)
        let several = place(["app": "target", "title": "Fractions test window", "display": "1", "columns": 2, "first": 1])
        check("a title three windows have", several.isError && several.text.hasPrefix("3 windows have \"Fractions test window\" in their title: ") && several.text.hasSuffix("Say which with `window`."), several.text)
        let byApp = place(["app": "target", "display": "1", "columns": 3, "first": 3])
        check("by app alone: one of its windows", !byApp.isError && byApp.text.contains(", target \"Fractions test window ("), byApp.text)

        // A window that can't get as narrow as the place it's sent to.
        for (index, display) in displays.enumerated() {
            let area = display.area
            let column = Geometry.frame(.column(0, of: 6), in: area)
            guard column.width < 900 else { continue }
            let result = place(["window": wideNumber, "display": index + 1, "columns": 6, "first": 1])
            expect("\(display.name): too wide for a sixth", wide, CGRect(x: area.minX, y: area.minY, width: 900, height: area.height))
            check("\(display.name): too wide for a sixth is told", !result.isError && result.text.contains("but it didn't take column 1 of 6, full height exactly: that is \(Int(column.width)) × "), result.text)
        }

        // What can't be done says why, and moves nothing.
        _ = place(["window": number, "display": "1", "columns": 2, "first": 1])
        let before = normal.frame ?? .zero
        for (what, arguments, words) in [
            ("no place said", ["window": number, "columns": 2], "Say where the window goes"),
            ("a column past the last", ["window": number, "columns": 3, "first": 4], "With 3 columns, `first` and `last` go from 1 to 3"),
            ("last before first", ["window": number, "columns": 3, "first": 2, "last": 1], "first 2, last 1 can't be"),
            ("column zero", ["window": number, "columns": 3, "first": 0], "first 0, last 0 can't be"),
            ("seven columns", ["window": number, "columns": 7, "first": 1], "`columns` is a whole number from 1 to 6"),
            ("half a column", ["window": number, "columns": 2, "first": 1.5], "`first` is a whole number"),
            ("rows that aren't", ["window": number, "columns": 2, "first": 1, "rows": "middle"], "`rows` is \"full\", \"top\" or \"bottom\""),
            ("an argument that isn't", ["window": number, "column": 2, "first": 1], "place_window has no argument called `column`"),
            ("a window that isn't", ["window": 999_999_999, "columns": 2, "first": 1], "There's no window 999999999 now"),
            ("a window by something else than its number", ["window": "front", "columns": 2, "first": 1], "`window` is a window's number"),
            ("a display that isn't", ["window": number, "display": "9", "columns": 2, "first": 1], "There's no display 9."),
            ("a display's name that isn't", ["window": number, "display": "Nonesuch", "columns": 2, "first": 1], "No display is called \"Nonesuch\"."),
            ("an app that isn't", ["app": "Nonesuch App", "columns": 2, "first": 1], "No app called \"Nonesuch App\" is running."),
            ("a title that isn't", ["app": "target", "title": "nonesuch", "columns": 2, "first": 1], "No window of target has \"nonesuch\" in its title."),
        ] as [(String, [String: Any], String)] {
            let result = place(arguments)
            check(what, result.isError && result.text.contains(words), result.text)
        }
        expect("what can't be done moves nothing", normal, before)
        let stranger = client.request("tools/call", ["name": "close_window", "arguments": [String: Any]()])
        check("a tool that isn't", (stranger["error"] as? [String: Any])?["code"] as? Int == -32602, "\(stranger)")

        // The protocol's current way: no handshake, each request says what it is.
        let meta: [String: Any] = ["io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": [String: Any]()]
        let discovery = client.request("server/discover", ["_meta": meta])["result"] as? [String: Any] ?? [:]
        check("server/discover", (discovery["supportedVersions"] as? [String])?.first == "2026-07-28" && discovery["instructions"] is String, "\(discovery.keys.sorted())")
        let current = client.request("tools/call", ["name": "place_window", "arguments": ["window": number, "display": "1", "columns": 4, "first": 4], "_meta": meta])
        expect("the current way places too", normal, Geometry.frame(.column(3, of: 4), in: home.area))
        let currentResult = current["result"] as? [String: Any] ?? [:]
        check("the current way's result", currentResult["resultType"] as? String == "complete" && !MCPClient.outcome(of: current).isError, "\(current)")

        // Many calls at once, as an agent laying out a screen makes them.
        var waiting: Set<Int> = []
        for round in 0..<12 {
            let window = [number, wideNumber, fixedNumber][round % 3]
            waiting.insert(client.send("tools/call", ["name": "place_window", "arguments": ["window": window, "display": "1", "columns": 3, "first": round % 3 + 1]]))
            waiting.insert(client.send("tools/call", ["name": "list_windows", "arguments": [String: Any]()]))
        }
        var refused = 0
        while !waiting.isEmpty {
            let message = client.receive()
            guard let id = message["id"] as? Int, waiting.remove(id) != nil else { continue }
            if MCPClient.outcome(of: message).isError { refused += 1 }
        }
        check("24 calls at once", refused == 0, "\(refused) refused")
        expect("after them, the window is where the last call for it put it", normal, Geometry.frame(.column(0, of: 3), in: home.area))

        // "The window in front" is the user's: worked out, and not carried out.
        let focused = AXWindow.focused()
        let meant = try? tools.placement(["columns": 2, "first": 1])
        check("with no window said, it's the one in front", meant != nil && focused.map { meant!.window.isSame(as: $0) } == true, meant == nil ? "nothing" : "another window")
        check("the user's window is where it was", usersWindow?.frame == usersFrame)

        // With the app gone, the server says so.
        socket.close()
        let nobody = client.call("list_windows")
        check("with the app gone", nobody.isError && nobody.text.hasPrefix("Fractions isn't running."), nobody.text)
        check("the server ends when its input does", client.stop() == 0)

        for process in [normalProcess, wideProcess, fixedProcess] { process.terminate() }
        try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent)
        UserDefaults.standard.removePersistentDomain(forName: suite)
        print("a point short above the Dock:", short)
        print(failures == 0 ? "PASS \(checks) checks" : "FAILED \(failures) of \(checks) checks")
        exit(failures == 0 ? 0 : 1)
    }
}
