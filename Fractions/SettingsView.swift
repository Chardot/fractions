import SwiftUI

/// The panes of the settings window. Each is a tab of `SettingsWindow`.
enum SettingsPane: CaseIterable {
    case columns, halves, fractions, displays, general

    var title: String {
        switch self {
        case .columns: return "Columns"
        case .halves: return "Halves"
        case .fractions: return "Fractions"
        case .displays: return "Displays"
        case .general: return "General"
        }
    }

    var symbol: String {
        switch self {
        case .columns: return "rectangle.split.3x1"
        case .halves: return "rectangle.lefthalf.filled"
        case .fractions: return "square.grid.3x2"
        case .displays: return "display.2"
        case .general: return "gearshape"
        }
    }

    var height: CGFloat {
        switch self {
        case .columns: return 640
        case .halves: return 330
        case .fractions: return 640
        case .displays: return 390
        case .general: return 225
        }
    }

    static let width: CGFloat = 520
}

struct SettingsPaneView: View {
    let pane: SettingsPane
    @EnvironmentObject private var recorder: Recorder

    var body: some View {
        Group {
            switch pane {
            case .columns: ColumnsPane()
            case .halves: HalvesPane()
            case .fractions: FractionsPane()
            case .displays: DisplaysPane()
            case .general: GeneralPane()
            }
        }
        .formStyle(.grouped)
        .overlay(alignment: .bottom) {
            if let notice = recorder.notice {
                Text(notice)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.separator))
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: recorder.notice)
        .frame(width: SettingsPane.width, height: pane.height)
    }
}

// MARK: Panes

private struct ColumnsPane: View {
    var body: some View {
        Form {
            Section {
                ForEach(Action.divisions) { ShortcutRow(action: $0) }
            } header: {
                Text("Divide the display into")
            } footer: {
                Text("Each display keeps its own number of columns. The menu bar icon shows it.")
            }
            Section {
                ForEach(Action.columns) { ShortcutRow(action: $0) }
            } header: {
                Text("Put the window in")
            }
            Section {
                ForEach(Action.extensions) { ShortcutRow(action: $0, title: "Column \($0.number)") }
            } header: {
                Text("Stretch the window to")
            } footer: {
                Text("Widens the window until it also covers that column: from column 2, stretching to column 4 takes columns 2 to 4.")
            }
        }
    }
}

private struct HalvesPane: View {
    var body: some View {
        Form {
            Section {
                ForEach(Action.halves) { ShortcutRow(action: $0) }
            } footer: {
                Text("Top Half and Bottom Half keep the columns of a window that is already in some, so a column can be shared by two windows. Any other window takes the whole width.")
            }
        }
    }
}

private struct FractionsPane: View {
    private let names = [3: "Thirds", 4: "Fourths", 5: "Fifths", 6: "Sixths"]

    var body: some View {
        Form {
            Section {
                Text("Shortcuts that always go to the same place, whatever number of columns the display has. They start without one: click to record it.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(Action.fixedFractions), id: \.self) { count in
                Section(names[count] ?? "") {
                    ForEach(Action.parts(of: count)) { ShortcutRow(action: $0) }
                }
            }
        }
    }
}

private struct DisplaysPane: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var displays = Displays.all

    var body: some View {
        Form {
            Section {
                Picker("Place windows on", selection: target) {
                    Text("The display the window is on").tag(String?.none)
                    Divider()
                    ForEach(displays) { Text($0.name).tag(String?.some($0.id)) }
                    if let id = settings.targetDisplayID, !displays.contains(where: { $0.id == id }) {
                        Text("\(settings.targetDisplayName ?? "Chosen display") (not connected)").tag(String?.some(id))
                    }
                }
            } footer: {
                Text("With a display chosen, every shortcut sends the window in front there, wherever it is. While that display isn't connected, windows stay on their own.")
            }
            Section("Columns") {
                ForEach(displays) { display in
                    Picker(display.name, selection: division(of: display)) {
                        ForEach(2...Geometry.maximumColumns, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            Section("Move the window") {
                ShortcutRow(action: .nextDisplay, title: "To the next display")
                ShortcutRow(action: .previousDisplay, title: "To the previous display")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            displays = Displays.all
        }
    }

    private var target: Binding<String?> {
        Binding(
            get: { settings.targetDisplayID },
            set: { id in
                // The display that isn't connected can stay chosen, but not be chosen anew.
                if let id, id == settings.targetDisplayID { return }
                settings.setTarget(id.flatMap { id in displays.first { $0.id == id } })
            })
    }

    private func division(of display: Display) -> Binding<Int> {
        Binding(
            get: { settings.division(for: display) },
            set: { settings.setDivision($0, for: display) })
    }
}

private struct GeneralPane: View {
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var login: LoginItem
    @EnvironmentObject private var access: AccessibilityStatus

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { login.isEnabled }, set: { login.set($0) }))
                if let error = login.error {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
            }
            Section {
                LabeledContent("Accessibility access") {
                    if access.isTrusted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Open System Settings…") { Accessibility.openSettings() }
                    }
                }
            } footer: {
                Text(access.isTrusted
                     ? "Fractions moves windows through the accessibility features of macOS."
                     : "Fractions can't move windows until you turn it on in Privacy & Security › Accessibility.")
            }
            Section {
                LabeledContent("Shortcuts") {
                    Button("Restore Defaults") { shortcuts.restoreDefaults() }
                        .disabled(shortcuts.isDefault)
                }
            }
        }
        .onAppear { login.refresh() }
    }
}

// MARK: Rows

private extension Action {
    /// The column of the actions that have one.
    var number: Int {
        switch self {
        case .column(let index), .extend(let index): return index
        default: return 0
        }
    }
}

/// An action, its picture and the button that records its shortcut.
struct ShortcutRow: View {
    let action: Action
    var title: String?

    var body: some View {
        LabeledContent {
            RecorderButton(action: action)
        } label: {
            HStack(spacing: 10) {
                Image(nsImage: Glyphs.picture(for: action))
                    .foregroundStyle(.secondary)
                    .frame(width: 25)
                    .accessibilityHidden(true)
                Text(title ?? action.title)
            }
        }
    }
}

struct RecorderButton: View {
    let action: Action
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var recorder: Recorder
    @EnvironmentObject private var hotKeys: HotKeyCenter

    var body: some View {
        let shortcut = shortcuts.shortcut(for: action)
        let isRecording = recorder.target == action
        HStack(spacing: 6) {
            if hotKeys.failed.contains(action), !isRecording {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help("macOS didn't accept this shortcut. Another app may be using it.")
                    .accessibilityLabel("Shortcut not available")
            }
            Button {
                if isRecording { recorder.stop() } else { recorder.start(action) }
            } label: {
                Text(isRecording ? "Type Shortcut" : shortcut?.description ?? "Record Shortcut")
                    .foregroundStyle(isRecording ? AnyShapeStyle(.tint) : AnyShapeStyle(shortcut == nil ? .secondary : .primary))
                    .frame(width: 116)
            }
            .help(isRecording
                  ? "Press the keys for “\(action.title)”. Esc cancels, Delete removes the shortcut."
                  : "Click, then press the new shortcut")
            Button {
                shortcuts.set(nil, for: action)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .help("Remove this shortcut")
            .accessibilityLabel("Remove the shortcut for \(action.title)")
            .opacity(shortcut == nil || isRecording ? 0 : 1)
            .disabled(shortcut == nil || isRecording)
        }
    }
}
