import Foundation

// The panel can also show the report of the job whose Full report was pressed; the window shows every job's report
// on the job's page.
enum PanelPage: Equatable {
    case chat
    case settings
    case report(UUID)
}
