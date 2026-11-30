import Foundation

// The chats of one day in the left column, under "Today", "Yesterday" or the day's date.
struct ChatDay: Identifiable {
    let id: Date
    let title: String
    let chats: [ChatSummary]

    // The chats come newest activity first, so the days do too.
    static func days(of chats: [ChatSummary], now: Date, calendar: Calendar) -> [ChatDay] {
        var days: [ChatDay] = []
        for chat in chats {
            let day = calendar.startOfDay(for: chat.lastActivity)
            if let last = days.last, last.id == day {
                days[days.count - 1] = ChatDay(id: day, title: last.title, chats: last.chats + [chat])
            } else {
                days.append(ChatDay(id: day, title: title(of: day, now: now, calendar: calendar), chats: [chat]))
            }
        }
        return days
    }

    private static func title(of day: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(day, inSameDayAs: now) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let isThisYear = calendar.isDate(day, equalTo: now, toGranularity: .year)
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.wide)
        return day.formatted(isThisYear ? format : format.year())
    }
}
