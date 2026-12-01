import Foundation

// The left column's parts: the pinned chats in the order they were pinned, the other chats by day, and the archived
// chats, newest activity first. An archived chat is only under "Archived", also when it is pinned.
struct ChatSections {
    let pinned: [ChatSummary]
    let days: [ChatDay]
    let archived: [ChatSummary]

    init(_ chats: [ChatSummary], now: Date, calendar: Calendar) {
        let listed = chats.filter { !$0.marks.isArchived }
        pinned = listed.filter(\.marks.isPinned).sorted { ($0.marks.pinOrder ?? 0) < ($1.marks.pinOrder ?? 0) }
        days = ChatDay.days(of: listed.filter { !$0.marks.isPinned }, now: now, calendar: calendar)
        archived = chats.filter(\.marks.isArchived)
    }
}
