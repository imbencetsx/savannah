import Foundation

/// A second savannah beside the installed one, to try things in without
/// touching it: `./savannah.sh copy Play` makes "[savannah] Play.app", with
/// a bundle id of its own (so its own settings, sign-ins and site data) and
/// Info.plist's SavannahCopy naming it. Its session, pins, history and the
/// rest live in "Search (savannah Play)" beside "Search" (Store.folder), and
/// it never updates itself: an update would swap in the installed app's
/// bundle id and send it into the main app's data.
enum SavannahCopy {
    /// The copy's name, letters, digits, spaces and dashes only; nil for the
    /// savannah you use every day.
    static let name: String? = {
        guard let raw = Bundle.main.infoDictionary?["SavannahCopy"] as? String else { return nil }
        let clean = String(raw.filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == " " || $0 == "-" })
            .trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? nil : clean
    }()

    /// Its folder in Application Support.
    static var folder: String? { name.map { "Search (savannah \($0))" } }
}
