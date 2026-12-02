import AppKit
import SwiftUI

enum BoardPaper {
    static let hex = "#fdfcf9"
    static let color = Color(red: 0.992, green: 0.988, blue: 0.976)
    static let nsColor = NSColor(red: 0.992, green: 0.988, blue: 0.976, alpha: 1)
    // The board under a 3D model: light grey-white, not pure white, so white parts keep their edges.
    static let modelHex = "#eef0f3"
    static let modelColor = Color(red: 0.933, green: 0.941, blue: 0.953)
    static let modelNSColor = NSColor(red: 0.933, green: 0.941, blue: 0.953, alpha: 1)
    static let ink = Color(red: 0.19, green: 0.17, blue: 0.27)
}
