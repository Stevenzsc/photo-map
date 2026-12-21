import Foundation

/// Looks up a UI string. Keys are the Chinese text; English lives in en.lproj.
/// Format arguments are always passed as strings and use %@.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

func L(_ key: String, _ args: String...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: args.map { $0 as CVarArg })
}
