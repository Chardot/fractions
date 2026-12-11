import Foundation

// Fractions' MCP server: the program an AI agent starts in order to place windows for the
// user. It speaks MCP over standard input and output (`MCPServer`) and passes each tool call
// on to the app it lives inside of (`AppLink`), which is the one that sees the windows and
// has the permission to move them.

// A client that goes away in the middle of an answer is an error to notice when writing, not
// a signal to die of.
signal(SIGPIPE, SIG_IGN)

let app = AppLink.enclosing()

if isatty(STDIN_FILENO) != 0 {
    // Started by hand in a terminal, where there's nobody to speak MCP with.
    let note = """
        fractions-mcp is Fractions' MCP server: an AI agent starts it to place windows in fractions of a display, and talks to it in MCP over standard input and output.
        To add it to Claude Code:  claude mcp add --scope user fractions -- "\(app.executablePath)"
        Other agents take that same path as the command of a stdio MCP server.

        """
    FileHandle.standardError.write(Data(note.utf8))
}

MCPServer(app: app).run()
