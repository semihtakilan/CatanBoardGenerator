/// Compares version numbers the way the App Store writes them: "1.10" is later than
/// "1.9", and "2" is the same version as "2.0".
public enum AppVersion {
    /// The numbers of a version, without the zeros at its end: "1.2.0" is [1, 2].
    /// Anything that is not a number counts as 0, so "1.2-beta" reads as "1.2".
    static func numbers(_ version: String) -> [Int] {
        var parts = version.split(separator: ".", omittingEmptySubsequences: false).map { part in
            Int(part.prefix { $0.isASCII && $0.isNumber }) ?? 0
        }
        while parts.last == 0 { parts.removeLast() }
        return parts
    }

    /// Whether `version` is later than `other`.
    public static func isNewer(_ version: String, than other: String) -> Bool {
        let a = numbers(version), b = numbers(other)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
