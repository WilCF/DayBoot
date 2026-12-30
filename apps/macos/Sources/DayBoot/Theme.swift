import SwiftUI
import DayBootCore

/// Wires UI colors strictly to GeneratedTokens (emitted by scripts/build-design-tokens.mjs
/// from design/tokens.json) so macOS and Web/iOS/Android share one WCAG 2.2 AA verified palette.
enum DayBootTheme {
    static let headerBlack = GeneratedTokens.headerBg
    static let canvasBackdrop = GeneratedTokens.backdrop
    static let sheetPaper = GeneratedTokens.surface
    static let rowTint = GeneratedTokens.surfaceMuted
    static let hairline = GeneratedTokens.border

    static let sageBanner = GeneratedTokens.bannerSageBg
    static let coralClosing = GeneratedTokens.bannerCoralBg
    static let coralClosingReady = GeneratedTokens.bannerCoralBg

    static let topPriorityFill = GeneratedTokens.tierTopBg
    static let importantFill = GeneratedTokens.tierImportantBg
    static let smallTaskFill = GeneratedTokens.tierSmallBg

    static let inkPrimary = GeneratedTokens.textPrimary
    static let inkSecondary = GeneratedTokens.textSecondary
    static let railText = GeneratedTokens.railText
    static let sageInk = GeneratedTokens.tierSmallFg
    static let bannerSageInk = GeneratedTokens.bannerSageFg
    static let bannerCoralInk = GeneratedTokens.bannerCoralFg
    static let amberWarning = GeneratedTokens.warningText
    static let amberSoft = GeneratedTokens.tierImportantBg

    static func fill(for tier: PriorityTier) -> Color {
        switch tier {
        case .topPriority: return topPriorityFill
        case .important: return importantFill
        case .smallTask: return smallTaskFill
        }
    }

    static func accentInk(for tier: PriorityTier) -> Color {
        switch tier {
        case .topPriority: return GeneratedTokens.tierTopFg
        case .important: return GeneratedTokens.tierImportantFg
        case .smallTask: return GeneratedTokens.tierSmallFg
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
