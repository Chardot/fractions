import Foundation

/// The tools Fractions' MCP server offers, as an agent is told about them. What carries them
/// out is the app (`MCPTools`, there); here is only what a model reads to decide when to
/// call one and how.
enum MCPTool {
    static let all: [[String: Any]] = [list, place]

    static var names: [String] {
        all.compactMap { $0["name"] as? String }
    }

    /// What a model is told about the server as a whole.
    static let instructions = """
        Fractions is a macOS menu bar app that places windows in fractions of a display — halves, thirds, quarters, fifths, sixths, and several of them side by side — which the user does with keyboard shortcuts. This server lets you do it for them: when they ask you to put a window somewhere ("put Safari on the left half", "this window in the middle third", "Xcode on the big monitor, two thirds wide"), call place_window.

        A place is said in columns. Think of the display as `columns` equal columns side by side, numbered from 1 at the left, and say which of them the window takes with `first` and, if it takes more than one, `last`. The left half is columns 2, first 1. The middle third is columns 3, first 2. The right two thirds are columns 3, first 2, last 3. The whole display is columns 1, first 1. `rows` cuts that to the top or the bottom half of the display's height, which is how a quarter in a corner is said: columns 2, first 2, rows "top" is the top right one. When the user speaks of a column without saying of how many ("put it in column 2"), they mean their own columns: leave `columns` out, and the number they have that display divided into is used.

        Call list_windows when you need to know what there is: which windows are open, the number to name each one by, where each is now, which displays are connected and how the user has them divided. For the window the user is in ("this window") or the window an app has in front there's no need: place_window takes the window in front when it's told nothing else, and an app's name as `app`.

        place_window moves and resizes one window and does nothing else: it doesn't bring the window to the front, and it leaves the user's settings in Fractions as they are. To lay out several windows, call it once for each. Fractions has to be running.
        """

    private static let list: [String: Any] = [
        "name": "list_windows",
        "title": "See the windows and the displays",
        "description": """
            See which windows are open and where. Returns every app's windows, the app in front first: each with the number to name it by in place_window, the display it's on and the place it takes there, in the same terms place_window takes ("column 1 of 2, full height"), or its size and position if it's placed freely. Also the displays that are connected, numbered from left to right, with their names, the room each has for windows and how many columns the user has it divided into.

            Call it to find the window the user means when it isn't the one in front, to see how windows are laid out before rearranging them, or to find out which display is which. It shows the moment it's called: windows open, close and move, so call it again rather than trusting an earlier answer.
            """,
        "inputSchema": [
            "type": "object",
            "properties": [String: Any](),
            "additionalProperties": false,
        ] as [String: Any],
        "annotations": [
            "title": "See the windows and the displays",
            "readOnlyHint": true,
            "openWorldHint": false,
        ] as [String: Any],
    ]

    private static let place: [String: Any] = [
        "name": "place_window",
        "title": "Place a window in a fraction of a display",
        "description": """
            Put a window in a fraction of a display: it's moved and resized to take one or more of `columns` equal columns, at the display's full height or in its top or bottom half. Halves, thirds, quarters, fifths and sixths, any run of them (the two left thirds), and the whole display.

            Which window: the one the user is working in, if nothing else is said; an app's front window, by the app's name as `app`; or any window, by its number from list_windows as `window`. Where: `columns`, `first` and `last` — the left half is columns 2, first 1; the middle third is columns 3, first 2; the right two thirds are columns 3, first 2, last 3; the whole display is columns 1, first 1 — and `rows` for the top or bottom half of that. The answer says where the window ended up, which for a window that can't be resized, or can't get that small, is as near as it allows.

            Only that window changes, and only its place: it isn't brought to the front. A window that's minimized or in full screen can't be placed until the user brings it back.
            """,
        "inputSchema": [
            "type": "object",
            "properties": [
                "window": [
                    "type": "integer",
                    "description": "The window, by its number from list_windows. Left out, and `app` and `title` too: the window in front, the one the user is working in.",
                ] as [String: Any],
                "app": [
                    "type": "string",
                    "description": "An app's name (\"Safari\"), instead of `window`: places the window that app has in front, or with `title`, the one of its windows with that title.",
                ] as [String: Any],
                "title": [
                    "type": "string",
                    "description": "Text that's in the window's title, to pick one of an app's windows, or to find a window by its title alone. It has to match one window only.",
                ] as [String: Any],
                "display": [
                    "type": "string",
                    "description": "The display to put the window on: its number counted from the left (\"1\") or its name, as list_windows gives them. Left out: the display the user has chosen in Fractions to place windows on, if they've chosen one, and otherwise the display the window is on.",
                ] as [String: Any],
                "columns": [
                    "type": "integer",
                    "minimum": 1,
                    "maximum": 6,
                    "description": "How many equal columns to think of the display as divided into: 2 for halves, 3 for thirds, and so on up to 6; 1 for the whole width. Left out: the number the user has that display divided into, which is what they mean by \"column 2\".",
                ] as [String: Any],
                "first": [
                    "type": "integer",
                    "minimum": 1,
                    "maximum": 6,
                    "description": "The column the window starts at, counted from 1 at the left.",
                ] as [String: Any],
                "last": [
                    "type": "integer",
                    "minimum": 1,
                    "maximum": 6,
                    "description": "The column the window ends at, when it takes more than one. Left out: the same as `first`, a single column.",
                ] as [String: Any],
                "rows": [
                    "type": "string",
                    "enum": ["full", "top", "bottom"],
                    "description": "How much of the display's height: all of it (\"full\", which it is when left out), or its top or bottom half.",
                ] as [String: Any],
            ] as [String: Any],
            "required": ["first"],
            "additionalProperties": false,
        ] as [String: Any],
        "annotations": [
            "title": "Place a window in a fraction of a display",
            "readOnlyHint": false,
            "destructiveHint": false,
            "idempotentHint": true,
            "openWorldHint": false,
        ] as [String: Any],
    ]
}
