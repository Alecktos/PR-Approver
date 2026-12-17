import PRApproverCore
import SwiftUI

/// Switches the language reviews and walkthroughs are shown in.
struct ContentLanguagePicker: View {
    @AppStorage(ContentLanguage.storageKey) private var language = ContentLanguage.app

    var body: some View {
        Picker("Language", selection: $language) {
            ForEach(ContentLanguage.allCases, id: \.self) { language in
                Text(verbatim: language.name).tag(language)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("The language Claude’s text is shown in")
    }
}

/// Shows that Claude is translating into the chosen language, or why it couldn't.
struct TranslationStatus: View {
    let language: ContentLanguage
    let isTranslating: Bool
    let error: String?
    let retry: () -> Void

    var body: some View {
        if isTranslating {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Claude is translating into \(language.name)…")
            }
        } else if let error {
            HStack {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.attention)
                Button("Try Again", action: retry)
            }
        }
    }
}
