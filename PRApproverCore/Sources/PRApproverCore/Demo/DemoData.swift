#if DEBUG
    import Foundation

    /// Keeps the demo from calling Claude, and GitHub too, whose token comes from `gh`.
    nonisolated enum DemoError: LocalizedError {
        case toolsAreOff

        var errorDescription: String? {
            switch self {
            case .toolsAreOff: "Claude and GitHub can’t be used in demo mode."
            }
        }
    }

    /// Made-up pull requests with Claude's reviews, a walkthrough and a chat, for
    /// showing the app without a GitHub account or Claude, as in screenshots.
    /// Debug builds launched with `-DemoMode YES` use them.
    public nonisolated enum DemoData {
        public static var isOn: Bool {
            UserDefaults.standard.bool(forKey: "DemoMode")
        }

        /// The only language the demo's reviews and walkthroughs are written in.
        static let language = ContentLanguage.english

        /// A fresh folder each launch in place of the app's own, holding the demo's
        /// reviews, walkthroughs and chats, so the demo never reads or changes the
        /// user's saved ones. Each demo has its own, so several can run at once.
        static let folder: URL = {
            let name = "PR Approver Demo \(ProcessInfo.processInfo.processIdentifier)"
            let folder = URL.temporaryDirectory.appending(path: name, directoryHint: .isDirectory)
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            try? encoder.encode(reviews).write(to: folder.appending(path: "reviews.json"))
            try? encoder.encode(walkthroughs).write(to: folder.appending(path: "walkthroughs.json"))
            try? encoder.encode(chats).write(to: folder.appending(path: "chats.json"))
            return folder
        }()

        /// The PR the review, walkthrough and chat are about.
        public static let featured = pr(
            214, in: "weather-app", "Show the last forecast when offline", by: "dev-heron", hoursAgo: 3,
            checks: .success, review: .reviewRequired
        )

        public static let dependabot = [
            pr(220, in: "weather-app", "Bump swift-argument-parser from 1.5.0 to 1.6.1", by: dependabotLogin, hoursAgo: 5),
            pr(91, in: "payments-api", "Bump express from 4.21.1 to 4.21.2", by: dependabotLogin, hoursAgo: 20),
            pr(92, in: "payments-api", "Bump jest from 29.7.0 to 30.0.5", by: dependabotLogin, hoursAgo: 20, checks: .failure),
            pr(44, in: "design-tokens", "Bump style-dictionary from 4.2.0 to 4.3.3", by: dependabotLogin, hoursAgo: 30),
            pr(45, in: "design-tokens", "Bump the npm_and_yarn group with 2 updates", by: dependabotLogin, hoursAgo: 1, checks: .pending),
            pr(310, in: "storefront", "Bump golang.org/x/net from 0.30.0 to 0.33.0", by: dependabotLogin, hoursAgo: 52),
        ]

        public static let dependabotApprovedByMe = [
            pr(
                305, in: "storefront", "Bump github.com/stretchr/testify from 1.9.0 to 1.10.0", by: dependabotLogin, hoursAgo: 75,
                review: .approved, approvedBy: ["dev-otter"]
            )
        ]

        private static let retries = pr(
            88, in: "payments-api", "Retry failed webhook deliveries with backoff", by: "dev-lynx", hoursAgo: 26, checks: .pending
        )
        private static let darkTokens = pr(41, in: "design-tokens", "Add dark mode colour tokens", by: "dev-otter", hoursAgo: 8)
        private static let keychain = pr(
            209, in: "weather-app", "Move API keys to the keychain", by: "dev-wren", hoursAgo: 49, checks: .failure,
            review: .changesRequested
        )

        public static let involved: [Involvement: [PullRequest]] = [
            .reviewRequested: [featured, retries, darkTokens],
            .authored: [
                pr(
                    216, in: "weather-app", "Add an hourly forecast chart", by: "dev-sparrow", hoursAgo: 22, review: .approved,
                    approvedBy: ["dev-heron", "dev-otter"]
                )
            ],
            .participating: [keychain],
        ]

        public static let approvedByMe = [
            pr(85, in: "payments-api", "Log the request id with every error", by: "dev-otter", hoursAgo: 70, review: .approved)
        ]

        private static let dependabotLogin = "dependabot"

        private static func pr(
            _ number: Int, in repository: String, _ title: String, by author: String, hoursAgo: Double,
            checks: CheckState = .success, review: ReviewDecision = .reviewRequired, approvedBy: [String] = []
        ) -> PullRequest {
            PullRequest(
                id: "demo-\(repository)-\(number)", repository: "example/\(repository)", number: number, title: title, author: author,
                url: URL(string: "https://github.com/example/\(repository)/pull/\(number)")!,
                createdAt: .now.addingTimeInterval(-hoursAgo * 3600), isDraft: false, headCommit: "demo\(number)", baseBranch: "main",
                headBranch: "offline-forecast", headRepository: "example/\(repository)",
                checks: checks, review: review, approvedBy: approvedBy,
                awaitsRequestedChanges: review == .changesRequested
            )
        }

        // MARK: Changed files

        public static func changedFiles(of pr: PullRequest) -> [ChangedFile] {
            pr.id == featured.id ? files : []
        }

        private static let storePath = "Sources/Forecast/ForecastStore.swift"
        private static let cachePath = "Sources/Forecast/ForecastCache.swift"
        private static let viewPath = "Sources/Forecast/ForecastView.swift"
        private static let modelPath = "Sources/Forecast/Forecast.swift"
        private static let testsPath = "Tests/ForecastTests/ForecastCacheTests.swift"

        private static let files = [
            file(modelPath, .modified, patch: modelPatch),
            file(cachePath, .added, patch: cachePatch),
            file(storePath, .modified, patch: storePatch),
            file(viewPath, .modified, patch: viewPatch),
            file(testsPath, .added, patch: testsPatch),
        ]

        /// A blank context line is a lone space, which the string literals below can't keep.
        private static func file(_ path: String, _ status: ChangedFile.Status, patch: String) -> ChangedFile {
            let lines = DiffLine.lines(
                ofPatch: patch.split(separator: "\n", omittingEmptySubsequences: false).map { $0.isEmpty ? " " : $0 }.joined(
                    separator: "\n"))
            return ChangedFile(
                path: path, previousPath: nil, status: status, additions: lines.count { $0.kind == .added },
                deletions: lines.count { $0.kind == .removed }, lines: lines
            )
        }

        private static func diff(of path: String) -> [DiffLine] {
            files.first { $0.path == path }?.lines ?? []
        }

        /// The positions in the file's diff from the first line containing `start` to the last one containing `end`.
        private static func range(in path: String, from start: String, through end: String) -> ClosedRange<Int> {
            let lines = diff(of: path)
            let first = lines.firstIndex { $0.text.contains(start) } ?? 0
            let last = lines[first...].lastIndex { $0.text.contains(end) } ?? first
            return first...last
        }

        private static func line(in path: String, containing text: String) -> Int? {
            diff(of: path).first { $0.text.contains(text) }?.newNumber
        }

        private static let modelPatch = """
            @@ -1,6 +1,6 @@
             import Foundation

            -struct Forecast: Decodable {
            +struct Forecast: Codable, Equatable {
                 let location: Location
                 let days: [Day]
                 let updated: Date
            """

        private static let cachePatch = #"""
            @@ -0,0 +1,25 @@
            +import Foundation
            +
            +/// Keeps the last forecast for each location on disk, so it can be shown offline.
            +struct ForecastCache {
            +    private let folder: URL
            +
            +    init(folder: URL = .cachesDirectory.appending(path: "Forecasts")) {
            +        self.folder = folder
            +    }
            +
            +    func save(_ forecast: Forecast, for location: Location) throws {
            +        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            +        let data = try JSONEncoder().encode(forecast)
            +        try data.write(to: file(for: location))
            +    }
            +
            +    func forecast(for location: Location) -> Forecast? {
            +        guard let data = try? Data(contentsOf: file(for: location)) else { return nil }
            +        return try! JSONDecoder().decode(Forecast.self, from: data)
            +    }
            +
            +    private func file(for location: Location) -> URL {
            +        folder.appending(path: "\(location.id).json")
            +    }
            +}
            """#

        private static let storePatch = """
            @@ -12,15 +12,26 @@ final class ForecastStore {
                 private(set) var forecast: Forecast?
                 private(set) var error: Error?
            +    private(set) var isShowingSavedForecast = false
                 private let client: WeatherClient
            +    private let cache: ForecastCache

            -    init(client: WeatherClient) {
            +    init(client: WeatherClient, cache: ForecastCache = ForecastCache()) {
                     self.client = client
            +        self.cache = cache
                 }

                 func load(for location: Location) async {
                     do {
            -            forecast = try await client.forecast(for: location)
            +            let fresh = try await client.forecast(for: location)
            +            forecast = fresh
            +            isShowingSavedForecast = false
            +            try? cache.save(fresh, for: location)
                     } catch {
            -            self.error = error
            +            if let saved = cache.forecast(for: location) {
            +                forecast = saved
            +                isShowingSavedForecast = true
            +            } else {
            +                self.error = error
            +            }
                     }
                 }
            """

        private static let viewPatch = """
            @@ -20,5 +20,10 @@ struct ForecastView: View {
                 var body: some View {
                     VStack(alignment: .leading, spacing: 12) {
            +            if store.isShowingSavedForecast {
            +                Label("Offline: showing the last saved forecast", systemImage: "wifi.slash")
            +                    .font(.footnote)
            +                    .foregroundStyle(.secondary)
            +            }
                         if let forecast = store.forecast {
                             ForecastList(days: forecast.days)
                         }
            """

        private static let testsPatch = """
            @@ -0,0 +1,17 @@
            +import Foundation
            +import Testing
            +
            +@testable import Forecast
            +
            +struct ForecastCacheTests {
            +    let cache = ForecastCache(folder: .temporaryDirectory.appending(path: UUID().uuidString))
            +
            +    @Test func readsBackWhatItSaved() throws {
            +        try cache.save(.sample, for: .sample)
            +        #expect(cache.forecast(for: .sample) == .sample)
            +    }
            +
            +    @Test func hasNothingForANewLocation() {
            +        #expect(cache.forecast(for: .sample) == nil)
            +    }
            +}
            """

        // MARK: Claude

        private static let activity = ClaudeActivity(
            checkout: nil,
            entries: [
                .step(.run(command: "gh pr view \(featured.url.absoluteString) --json title,body,files")),
                .step(.readDiff),
                .step(.read(path: "CLAUDE.md")),
                .step(.read(path: storePath)),
                .step(.search(pattern: "ForecastCache(")),
                .text("The cache is only read when a fetch fails, so I’m checking what happens when its file is damaged."),
                .step(.read(path: modelPath)),
            ]
        )

        static let reviews: [PullRequest.ID: PRReview] = [
            featured.id: PRReview(
                commit: featured.headCommit, date: .now.addingTimeInterval(-40 * 60), language: .english,
                summary: """
                    Adds an on-disk cache so the forecast screen can show the last forecast when the network is down. \
                    The approach is sound, but reading a damaged cache file crashes the app.
                    """,
                findings: [
                    PRReview.Finding(
                        level: .blocking, category: "Bug", title: "A damaged cache file crashes the app", path: cachePath,
                        line: line(in: cachePath, containing: "try!"),
                        details: """
                            `forecast(for:)` decodes with `try!`, so a half-written file, or one saved before `Forecast` \
                            changed shape, ends the app as soon as it's offline.
                            """,
                        fix: "Decode with `try?` and delete the file when it can't be read."
                    ),
                    PRReview.Finding(
                        level: .shouldFix, category: "Design", title: "Old forecasts look like today's", path: viewPath,
                        line: line(in: viewPath, containing: "Offline:"),
                        details: """
                            The offline notice doesn't say how old the saved forecast is, and nothing ever expires it. \
                            After a week offline the screen shows last week's weather.
                            """,
                        fix: "Show `forecast.updated` in the notice, and ignore saved forecasts older than a day."
                    ),
                    PRReview.Finding(
                        level: .nit, category: "Style", title: "Write the cache file atomically", path: cachePath,
                        line: line(in: cachePath, containing: "data.write"),
                        details: "`data.write(to:)` writes in place, so a crash halfway leaves a broken file behind.",
                        fix: "Pass `options: .atomic`."
                    ),
                ],
                activity: activity
            ),
            retries.id: PRReview(
                commit: retries.headCommit, date: .now.addingTimeInterval(-5 * 3600), language: .english,
                summary: "Retries failed webhook deliveries up to five times with exponential backoff, and records each attempt.",
                findings: [
                    PRReview.Finding(
                        level: .shouldFix, category: "Bug", title: "Retries can outlive the delivery's deadline", path: nil, line: nil,
                        details: "The last retry can start after the 24-hour window in which the receiver accepts the event.",
                        fix: "Stop retrying once the next attempt would fall after the deadline."
                    ),
                    PRReview.Finding(
                        level: .nit, category: "Tests", title: "No test for the jitter", path: nil, line: nil,
                        details: "The tests fix the random jitter at zero, so its bounds are never checked.",
                        fix: "Inject the random source and test both ends of the range."
                    ),
                ]
            ),
            darkTokens.id: PRReview(
                commit: darkTokens.headCommit, date: .now.addingTimeInterval(-6 * 3600), language: .english,
                summary: "Adds a dark variant for every colour token and generates both sets from one source file.",
                findings: []
            ),
            keychain.id: PRReview(
                commit: keychain.headCommit, date: .now.addingTimeInterval(-20 * 3600), language: .english,
                summary: "Moves the weather service's API key from the app's settings file into the keychain.",
                findings: [
                    PRReview.Finding(
                        level: .shouldFix, category: "Security", title: "The old key stays in the settings file", path: nil, line: nil,
                        details: "Existing installs copy the key into the keychain but never remove it from the settings file.",
                        fix: "Delete the key from the settings file once it's in the keychain."
                    )
                ]
            ),
        ]

        public static var featuredReview: PRReview? { reviews[featured.id] }

        /// The finding about writing the cache file atomically.
        public static let fixedFinding = 2

        public static let fix = PRFix(
            summary: """
                The cache file is now written with `options: .atomic`, so a crash halfway leaves the previous file in place. \
                Nothing else needed to change.
                """,
            commitMessage: "Write the forecast cache file atomically",
            files: [
                file(
                    cachePath, .modified,
                    patch: """
                        @@ -11,7 +11,7 @@ struct ForecastCache {
                             func save(_ forecast: Forecast, for location: Location) throws {
                                 try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                                 let data = try JSONEncoder().encode(forecast)
                        -        try data.write(to: file(for: location))
                        +        try data.write(to: file(for: location), options: .atomic)
                             }
                         
                             func forecast(for location: Location) -> Forecast? {
                        """)
            ]
        )

        static let walkthroughs: [PullRequest.ID: PRWalkthrough] = [
            featured.id: PRWalkthrough(
                commit: featured.headCommit, date: .now.addingTimeInterval(-10 * 60), language: .english,
                overview: """
                    This PR keeps the forecast screen useful without a network connection. Every forecast the app fetches \
                    is now saved on disk, and when a fetch fails the screen falls back to the last saved one and says so. \
                    The story follows two flows: saving a fresh forecast, and showing a saved one offline.
                    """,
                flows: [savingFlow, offlineFlow], activity: activity
            )
        ]

        private static let savingFlow = PRWalkthrough.Flow(
            title: "Saving each fresh forecast",
            story: """
                It starts when the forecast screen asks `ForecastStore` to load a location, and ends with the forecast \
                written to a JSON file in the caches folder. Before this PR the store only kept it in memory.
                """,
            steps: [
                step(
                    "The store gets a cache", .coreLogic, storePath, from: "private(set) var forecast", through: "self.cache = cache",
                    """
                    `ForecastStore` now takes a `ForecastCache`, with a default so existing callers don't change. \
                    Tests can hand it a cache that writes to a temporary folder instead.
                    """
                ),
                step(
                    "A fresh forecast is saved", .coreLogic, storePath, from: "func load", through: "try? cache.save",
                    """
                    When `client.forecast(for:)` succeeds, the store shows the forecast as before, clears \
                    `isShowingSavedForecast` and passes the forecast on to `cache.save`.
                    """,
                    watchFor: "`try?` ignores a failed save, so the cache can quietly stay on an old forecast."
                ),
                step(
                    "Forecasts become files", .data, cachePath, from: "func save", through: "try data.write",
                    """
                    `save` creates the cache folder when it's missing and writes the forecast as JSON, one file per \
                    location. This is why `Forecast` is now `Codable` rather than only `Decodable`.
                    """,
                    watchFor: "The file isn't written atomically, so a crash halfway leaves a broken file."
                ),
            ]
        )

        private static let offlineFlow = PRWalkthrough.Flow(
            title: "Showing the last forecast offline",
            story: """
                It starts when fetching a forecast fails, for example without a network, and ends with the screen showing \
                the saved forecast under an offline notice. Before this PR the screen showed only the error.
                """,
            steps: [
                step(
                    "Falling back to the saved forecast", .coreLogic, storePath, from: "} catch {", through: "            }",
                    """
                    In the `catch`, the store now asks the cache for the location's forecast before giving up. When there \
                    is one, it shows it and sets `isShowingSavedForecast`; only without one does it keep the error.
                    """
                ),
                step(
                    "Reading the file back", .data, cachePath, from: "func forecast(for", through: "try!",
                    """
                    The cache looks up the file for the location from the step before. It returns `nil` when there is \
                    none, and otherwise decodes the forecast that `save` wrote.
                    """,
                    watchFor: "`try!` crashes the app when the file is damaged or was saved by an older `Forecast`."
                ),
                step(
                    "Telling the user", .userInterface, viewPath, from: "var body", through: "ForecastList",
                    """
                    Back on screen, the view reads `isShowingSavedForecast` and puts an offline notice above the list, \
                    so a saved forecast isn't mistaken for a fresh one.
                    """
                ),
                step(
                    "The tests", .tests, testsPath, from: "struct ForecastCacheTests", through: "== nil",
                    """
                    The tests save a forecast to a temporary folder and read it back, and check that a new location has \
                    nothing saved. The damaged-file case from step 2 isn't tested.
                    """
                ),
            ]
        )

        private static func step(
            _ title: String, _ role: PRWalkthrough.Role, _ path: String, from start: String, through end: String,
            _ explanation: String, watchFor: String? = nil
        ) -> PRWalkthrough.Step {
            let excerpt = diff(of: path)[range(in: path, from: start, through: end)].map { line in
                PRWalkthrough.Line(kind: line.kind.walkthroughKind, number: line.newNumber, text: line.text)
            }
            return PRWalkthrough.Step(title: title, role: role, path: path, explanation: explanation, watchFor: watchFor, lines: excerpt)
        }

        /// The lines the chat's question is about, which the diff window picks.
        public static let pickedLines: PRChat.Lines = {
            let picked = range(in: cachePath, from: "func forecast(for", through: "try!")
            let lines = diff(of: cachePath)
            return PRChat.Lines(
                path: cachePath, range: picked, numbers: lines.numbers(in: picked) ?? "",
                excerpt: lines[picked].map(\.diffText).joined(separator: "\n")
            )
        }()

        static let chats: [PullRequest.ID: PRChat] = {
            var chat = PRChat()
            chat.ask("How could this crash? Only `save` ever writes the file.", about: .lines(pickedLines))
            chat.addReply(
                """
                `save` is the only writer, but two things can still leave a file that doesn't decode:

                1. The app is killed while `data.write(to:)` runs. Without `.atomic` the file is written in place, so \
                it can end up cut off halfway.
                2. A later version adds a property to `Forecast`. Files saved by the old version then lack it, and \
                decoding throws.

                Either way `try!` turns the error into a crash, and because the cache is only read when the network is \
                down, it happens exactly when the user needs the app most. Returning `nil` instead lets the store show \
                the error as before:

                ```swift
                guard let data = try? Data(contentsOf: file(for: location)),
                      let forecast = try? JSONDecoder().decode(Forecast.self, from: data)
                else { return nil }
                return forecast
                ```
                """, activity: activity
            )
            return [featured.id: chat]
        }()
    }

    nonisolated extension DiffLine.Kind {
        fileprivate var walkthroughKind: PRWalkthrough.Kind {
            switch self {
            case .added: .added
            case .removed: .removed
            case .context, .hunk: .context
            }
        }
    }
#endif
