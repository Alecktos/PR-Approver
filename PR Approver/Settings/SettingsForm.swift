import SwiftUI

struct SettingsForm: View {
    var body: some View {
        Form {
            LanguageSettings()
            RepositoryFolderSettings()
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
