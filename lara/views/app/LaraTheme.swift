//
//  LaraTheme.swift
//  lara
//
//  Minimal compatibility helpers kept for the merged tweak screens. The app
//  shell keeps lara's original UIKit/SwiftUI look; these modifiers are plain
//  pass-throughs so new tweak screens render as standard system Lists.
//

import SwiftUI

enum LaraTheme {
    static let accent = Color.accentColor
    static let accentPurple = Color.accentColor
    static let progressLight = Color.accentColor
    static let progressDark = Color.accentColor
    static let danger = Color.red
    static let dangerDark = Color.red
    static let rowBackground = Color.clear
    static let cardBackground = Color.clear
    static let cardStroke = Color.clear
}

extension View {
    func laraScreen() -> some View { self }
    func laraCardRow() -> some View { self }
    func laraGlassProminentButton(tint: Color = .red) -> some View {
        self.buttonStyle(.borderedProminent).tint(tint)
    }
    func laraGlassButton() -> some View {
        self.buttonStyle(.bordered)
    }
}
