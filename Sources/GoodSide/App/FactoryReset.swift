// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// "Reset everything": all that can be chosen is as on the first day again. The files of the user and their copies stay as they are.
@MainActor
enum FactoryReset {
    /// Without a change there is nothing to reset.
    static func isNeeded(_ settings: Settings, _ updates: UpdateController, opensAtLogin: Bool) -> Bool {
        settings.isChanged || Logo.image != nil || !updates.isAutomatic || opensAtLogin
    }

    static func run(_ settings: Settings, _ updates: UpdateController, _ library: Library, defaults: UserDefaults = AppPaths.defaults) {
        settings.reset()
        library.removeLogo()
        WindowPlaces.forget(defaults)
        updates.isAutomatic = true
        if LoginItem.isOn { LoginItem.set(false) }
        journal(J("All settings are as on the first day"))
    }
}
