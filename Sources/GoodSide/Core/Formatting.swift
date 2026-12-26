// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import Foundation

/// Moments, shares and sizes in the language of the app.
enum Fmt {
    /// Chinese and Japanese put no space between sentences.
    static var betweenSentences: String { ["ja", "zh-Hans", "zh-Hant"].contains(Loc.code) ? "" : " " }

    /// "02:30", or "2:30 AM" with a 12-hour clock.
    static func time(_ date: Date) -> String {
        guard [.zeroToTwentyThree, .oneToTwentyFour].contains(Loc.locale.hourCycle) else { return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Loc.locale)) }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// "0:07", "12:40", "1:02:03": a moment of a video.
    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds.isFinite ? seconds : 0)), h = whole / 3600, m = whole / 60 % 60, s = whole % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// "0:07.4": the same, but exact.
    static func moment(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds.isFinite ? seconds : 0) * 10).rounded())
        return clock(Double(tenths / 10)) + (Loc.locale.decimalSeparator ?? ".") + String(tenths % 10)
    }

    /// "5.0 s".
    static func seconds(_ seconds: Double) -> String {
        Duration.milliseconds(Int64((max(0, seconds) * 1000).rounded())).formatted(.units(allowed: [.seconds], width: .abbreviated, fractionalPart: .show(length: 1)).locale(Loc.locale))
    }

    /// "+20", "-15", "0": how far something is moved from where it was.
    static func signed(_ value: Double) -> String { Int(value.rounded()).formatted(.number.sign(strategy: .always(includingZero: false)).locale(Loc.locale)) }

    static func percent(_ value: Int) -> String { (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)).locale(Loc.locale)) }

    /// "231.1 MB".
    static func size(_ bytes: Int64) -> String { bytes.formatted(ByteCountFormatStyle(style: .file, locale: Loc.locale)) }

    // MARK: Paths and lists

    /// "~/Library/Caches". The mark keeps the first sign in its place where everything is written from right to left.
    static func path(_ path: String) -> String { "\u{200E}" + (path as NSString).abbreviatingWithTildeInPath }

    /// "Mail, Notes, Safari".
    static func list(_ words: [String]) -> String {
        let separator: String
        switch Loc.locale.language.languageCode?.identifier {
        case "ja", "zh": separator = "、"
        case "ar": separator = "، "
        default: separator = ", "
        }
        return words.joined(separator: separator)
    }
}
