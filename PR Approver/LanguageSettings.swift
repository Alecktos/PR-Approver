import AppKit
import SwiftUI

/// The language the app is shown in. A choice is saved as the app's own
/// `AppleLanguages`, the setting System Settings changes for one app, and
/// takes effect when the app next launches.
enum AppLanguage: Hashable {
    case system, english, swedish

    private static let languagesKey = "AppleLanguages"

    static let atLaunch = chosen

    static var chosen: AppLanguage {
        let appDefaults = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:))
        guard let preferred = (appDefaults?[languagesKey] as? [String])?.first else { return .system }
        switch Locale(identifier: preferred).language.languageCode {
        case .english: return .english
        case .swedish: return .swedish
        default: return .system
        }
    }

    func choose() {
        switch self {
        case .system: UserDefaults.standard.removeObject(forKey: Self.languagesKey)
        case .english: UserDefaults.standard.set(["en"], forKey: Self.languagesKey)
        case .swedish: UserDefaults.standard.set(["sv"], forKey: Self.languagesKey)
        }
    }
}

struct LanguageSettings: View {
    @State private var language = AppLanguage.chosen

    var body: some View {
        Form {
            Picker("Language", selection: $language) {
                Text("System Language").tag(AppLanguage.system)
                Text(verbatim: "English").tag(AppLanguage.english)
                Text(verbatim: "Svenska").tag(AppLanguage.swedish)
            }
            .onChange(of: language) { language.choose() }
            if language != AppLanguage.atLaunch {
                HStack {
                    Text("PR Approver changes language when it restarts.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now", action: relaunch)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
