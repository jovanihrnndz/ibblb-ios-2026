import SwiftUI

#if canImport(AppKit) && !canImport(UIKit)
import AppKit

extension CGColor {
    static var systemBackground: CGColor { NSColor.windowBackgroundColor.cgColor }
    static var secondarySystemBackground: CGColor { NSColor.controlBackgroundColor.cgColor }
    static var tertiarySystemBackground: CGColor { NSColor.controlBackgroundColor.cgColor }
    static var systemGroupedBackground: CGColor { NSColor.windowBackgroundColor.cgColor }
    static var secondarySystemGroupedBackground: CGColor { NSColor.controlBackgroundColor.cgColor }
    static var tertiarySystemGroupedBackground: CGColor { NSColor.controlBackgroundColor.cgColor }
    static var systemGray6: CGColor { NSColor.quaternaryLabelColor.cgColor }
    static var systemGray5: CGColor { NSColor.tertiaryLabelColor.cgColor }
    static var systemGray4: CGColor { NSColor.secondaryLabelColor.cgColor }
    static var systemGray3: CGColor { NSColor.separatorColor.cgColor }
    static var systemGray2: CGColor { NSColor.disabledControlTextColor.cgColor }
    static var systemGray: CGColor { NSColor.placeholderTextColor.cgColor }
}
#endif
