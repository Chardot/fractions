import Foundation
import ServiceManagement

/// Opening the app when the user logs in.
final class LoginItem: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    /// Why the last change didn't happen, if it didn't.
    @Published private(set) var error: String?

    func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        let enabled = SMAppService.mainApp.status == .enabled
        if enabled != isEnabled { isEnabled = enabled }
    }
}
