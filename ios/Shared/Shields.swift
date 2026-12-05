import FamilyControls
import Foundation
import ManagedSettings

enum Shields {
    static let maxWebDomains = 50
    private static let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("quartzo"))

    static func apply(_ state: MobileState, deep: Bool) {
        let selection = state.selection
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        let domains = Set(state.sites.prefix(maxWebDomains).map { WebDomain(domain: $0) })
        store.webContent.blockedByFilter = domains.isEmpty ? nil : .specific(domains)
        store.application.denyAppRemoval = deep ? true : nil
    }

    static func clear() {
        store.clearAllSettings()
    }
}
