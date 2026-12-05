import ManagedSettings
import ManagedSettingsUI
import UIKit

final class QuartzoShield: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(for: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(for: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(for: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(for: webDomain.domain)
    }

    private func make(for name: String?) -> ShieldConfiguration {
        let violet = UIColor(red: 0.65, green: 0.55, blue: 0.98, alpha: 1)
        let teal = UIColor(red: 0.37, green: 0.90, blue: 0.82, alpha: 1)
        var subtitle = "You're in a focus session."
        if let session = StateStore.load().session {
            let time = DateFormatter.localizedString(from: session.endsAt, dateStyle: .none, timeStyle: .short)
            let what = session.name.isEmpty ? "You're in a focus session" : "You're focusing on “\(session.name)”"
            subtitle = "\(what). Free at \(time)."
        }
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.043, green: 0.047, blue: 0.071, alpha: 0.9),
            icon: UIImage(systemName: "hourglass")?.withTintColor(violet, renderingMode: .alwaysOriginal),
            title: ShieldConfiguration.Label(text: "\(name ?? "This") can wait", color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: UIColor(white: 0.75, alpha: 1)),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Back to focus", color: .black),
            primaryButtonBackgroundColor: teal,
            secondaryButtonLabel: nil
        )
    }
}
