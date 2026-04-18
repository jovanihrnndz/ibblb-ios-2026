import Foundation

extension Date {
    var formattedSermonDate: String {
        formatted(date: .abbreviated, time: .omitted)
    }
}
