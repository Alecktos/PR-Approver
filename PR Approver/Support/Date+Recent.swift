import Foundation

extension Date {
    /// The time, with the date in front when it isn't today.
    var formattedAsRecent: String {
        formatted(date: Calendar.current.isDateInToday(self) ? .omitted : .abbreviated, time: .shortened)
    }
}
