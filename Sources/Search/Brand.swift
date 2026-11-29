import Foundation

// Wim — Web (browsing) Improved: a fork of Search by Office Commun.
//
// The name people see, in one place, and whether the services Office
// Commun runs for Search are used. They are theirs, for their app: the
// update feed (Updater.swift, with the developer tools packages and the AI
// engine it offers), news by email and the iPhone beta (OptIn.swift,
// IPhoneAsk.swift) and the feedback address (Links.swift). Wim leaves them
// off, and the code stays as it is upstream so `git merge upstream/main`
// stays easy.
enum Brand {
    static let name = "Wim"
    static let meaning = "Web (browsing) Improved"
    static let longName = "\(name) — \(meaning)"
    /// The bundle's copyright line, and the About window's without one.
    static let copyright = "\(name), a fork of Search · © Office Commun"
    /// Office Commun's update feed, email lists and iPhone beta.
    static let upstreamServices = false
    /// Whether the places that offer them are shown. A test run keeps them,
    /// so upstream's tests still cover their code: nothing there is sent
    /// without a press, and the feed is read only from a test's own
    /// (Updater.overridden).
    static var offersUpstream: Bool { upstreamServices || Store.testing }
    /// Where Help › Send Feedback… goes.
    static let issues = URL(string: "https://github.com/dmuko/Wim/issues/new")!
}
