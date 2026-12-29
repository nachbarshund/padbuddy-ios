import Foundation

/// Where the app sends people with questions. The pages live in the repository `padbuddy-homepage`. Apple requires the link to the
/// privacy policy inside the app (App Review Guidelines, 5.1.1) and an easy way to get in touch (1.5).
enum Support {
    static let address = "info@christopher-zotter.com"
    static let help = page("hilfe.html")
    static let privacy = page("datenschutz.html#app")
    static let imprint = page("impressum.html")

    /// The version in the subject saves a question back.
    static var mail: URL {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return URL(string: "mailto:\(address)?subject=PadBuddy%20\(version)")!
    }

    private static func page(_ path: String) -> URL { URL(string: "https://padbuddy-homepage.vercel.app/\(path)")! }
}
