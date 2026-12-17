import SwiftUI

/// The conversation with Claude about a pull request.
struct ChatPanel: View {
    let pr: PullRequest
    let chats: PRChats
    let review: PRReview?
    /// What the next question is about.
    let subject: PRChat.Subject
    @Binding var scope: QuestionScope
    let choices: [QuestionScope]
    /// Shows the lines or file an earlier question was about.
    let show: (PRChat.Subject) -> Void
    @State private var draft = ""
    @FocusState private var isDraftFocused: Bool

    private var messages: [PRChat.Message] { chats.chats[pr.id]?.messages ?? [] }
    private var isAnswering: Bool { chats.answering.contains(pr.id) }

    var body: some View {
        VStack(spacing: 0) {
            if messages.isEmpty {
                Suggestions { ask($0, about: $1) }
            } else {
                conversation
            }
            Divider()
            composer
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Start Over", systemImage: "arrow.counterclockwise") { chats.startOver(pr.id) }
                    .help("Forget this conversation and start a new one")
                    .disabled(messages.isEmpty || isAnswering)
            }
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(messages) { message in
                        MessageView(message: message, show: show)
                            .id(message.id)
                    }
                    status
                        .id(Self.statusID)
                }
                .padding(16)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: messages.count) {
                withAnimation { proxy.scrollTo(Self.statusID, anchor: .bottom) }
            }
        }
    }

    private static let statusID = "status"

    @ViewBuilder
    private var status: some View {
        if isAnswering {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Claude is reading the PR…").foregroundStyle(.secondary)
            }
        } else if let failure = chats.failures[pr.id] {
            VStack(alignment: .leading, spacing: 6) {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.attention)
                    .textSelection(.enabled)
                Button("Try Again") { chats.retry(pr, review: review) }
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(selection: $scope) {
                ForEach(choices, id: \.self) { choice in
                    Text(title(of: choice)).tag(choice)
                }
            } label: {
                Text("Ask about")
            }
            .pickerStyle(.menu)
            .fixedSize()
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask Claude a question", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...8)
                    .focused($isDraftFocused)
                    .onSubmit(send)
                Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .buttonStyle(.plain)
                    .foregroundStyle(canSend ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(12)
        .onAppear { isDraftFocused = true }
    }

    private func title(of choice: QuestionScope) -> String {
        switch choice {
        case .lines:
            if case .lines(let lines) = subject { return String(localized: "Lines \(lines.numbers) in \(lines.path.fileName)") }
            return String(localized: "The Picked Lines")
        case .file:
            if case .file(let path) = subject { return path.fileName }
            if case .lines(let lines) = subject { return lines.path.fileName }
            return String(localized: "The File")
        case .pullRequest:
            return String(localized: "The Whole PR")
        case .codebase:
            return String(localized: "The Codebase")
        }
    }

    private var canSend: Bool {
        !isAnswering && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        guard canSend else { return }
        ask(draft.trimmingCharacters(in: .whitespacesAndNewlines), about: subject)
        draft = ""
    }

    private func ask(_ question: String, about subject: PRChat.Subject) {
        chats.ask(question, about: subject, in: pr, review: review)
    }
}

private struct Suggestions: View {
    let ask: (String, PRChat.Subject) -> Void

    private let questions: [(String, PRChat.Subject)] = [
        (String(localized: "What does this PR change, and why?"), .pullRequest),
        (String(localized: "Which changes are the riskiest?"), .pullRequest),
        (String(localized: "How are the changes tested?"), .pullRequest),
        (String(localized: "How do the changes fit into the rest of the codebase?"), .codebase),
    ]

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 40))
                .foregroundStyle(.tint)
            Text("Ask Claude About This PR")
                .font(.title3.weight(.semibold))
            Text("Pick lines in the diff or a file to ask about them, or ask about the whole PR or the codebase. Claude reads the code on GitHub to answer, and knows its own review of the PR.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(questions, id: \.0) { question, subject in
                    Button(question) { ask(question, subject) }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MessageView: View {
    let message: PRChat.Message
    let show: (PRChat.Subject) -> Void

    var body: some View {
        switch message.author {
        case .developer:
            VStack(alignment: .trailing, spacing: 4) {
                if let subject = message.subject {
                    SubjectLabel(subject: subject, show: show)
                }
                Text(message.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.tint.opacity(0.15), in: .rect(cornerRadius: 12))
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 40)
        case .claude:
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkle")
                    .foregroundStyle(.tint)
                    .padding(.top, 2)
                    .accessibilityLabel("Claude")
                MarkdownView(text: message.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// What a question was about, which for lines and files can be clicked to show them again.
private struct SubjectLabel: View {
    let subject: PRChat.Subject
    let show: (PRChat.Subject) -> Void

    var body: some View {
        switch subject {
        case .pullRequest:
            Label("The whole PR", systemImage: "arrow.triangle.pull").labelStyle(SubjectLabelStyle())
        case .codebase:
            Label("The codebase", systemImage: "folder").labelStyle(SubjectLabelStyle())
        case .file(let path):
            Button { show(subject) } label: {
                Label(path.fileName, systemImage: "doc.text").labelStyle(SubjectLabelStyle())
            }
            .buttonStyle(.plain)
            .help(path)
        case .lines(let lines):
            Button { show(subject) } label: {
                Label(lines.path.fileName + ":" + lines.numbers, systemImage: "text.line.first.and.arrowtriangle.forward")
                    .labelStyle(SubjectLabelStyle())
            }
            .buttonStyle(.plain)
            .help(lines.path)
        }
    }
}

private struct SubjectLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Claude's Markdown, with fenced code blocks shown as code and the rest as
/// inline Markdown, which is as much as `Text` can show.
private struct MarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .prose(let prose):
                    Text(markdown(prose))
                case .code(let code, let language):
                    ScrollView(.horizontal) {
                        Text(language.map { SyntaxHighlighter(language: $0).highlight(code) } ?? AttributedString(code))
                            .font(.system(.callout, design: .monospaced))
                            .padding(10)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background.secondary, in: .rect(cornerRadius: 8))
                }
            }
        }
        .textSelection(.enabled)
    }

    private enum Block {
        case prose(String)
        case code(String, SyntaxLanguage?)
    }

    private var blocks: [Block] {
        var blocks: [Block] = []
        var lines: [Substring] = []
        var isInCode = false
        var codeLanguage: SyntaxLanguage?
        func finishBlock() {
            let content = lines.joined(separator: "\n")
            if isInCode {
                blocks.append(.code(content, codeLanguage))
            } else if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(.prose(content.trimmingCharacters(in: .newlines)))
            }
            lines = []
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                finishBlock()
                isInCode.toggle()
                codeLanguage = isInCode ? SyntaxLanguage(fenceInfo: String(trimmed.dropFirst(3))) : nil
            } else {
                lines.append(line)
            }
        }
        finishBlock()
        return blocks
    }
}

extension String {
    var fileName: String {
        split(separator: "/").last.map(String.init) ?? self
    }
}
