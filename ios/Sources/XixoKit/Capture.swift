import Foundation

public enum Capture {
    public static let archiveType = "application/x-webarchive"
    public static let pictureType = "application/pdf"

    public static func stem(title: String?, host: String?, at date: Date = .now, zone: TimeZone = .current) -> String {
        let cleaned = (title ?? "").unicodeScalars.map { scalar -> Character in
            "/\\:".unicodeScalars.contains(scalar) || scalar.value < 0x20 || scalar.value == 0x7f ? " " : Character(scalar)
        }
        var name = String(cleaned).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = String(name.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if name.isEmpty { name = host ?? "" }
        if name.isEmpty { name = "Page" }

        var style = Date.VerbatimFormatStyle(format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)",
                                             timeZone: zone, calendar: Calendar(identifier: .gregorian))
        style.locale = Locale(identifier: "en_US_POSIX")

        return "\(name) \(date.formatted(style))"
    }
}
