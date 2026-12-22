import SwiftUI
import UIKit

@main
struct ScreenTranslatorApp: App {
    init() {
        let bg = UIColor(red: 0.031, green: 0.063, blue: 0.122, alpha: 1)
        let card = UIColor(red: 0.043, green: 0.094, blue: 0.169, alpha: 1)
        let cyan = UIColor(red: 0.353, green: 0.820, blue: 1.000, alpha: 1)

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = bg
        tab.shadowColor = UIColor(red: 0.118, green: 0.227, blue: 0.373, alpha: 1)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = UIColor(red: 0.541, green: 0.627, blue: 0.741, alpha: 1)
            item.normal.titleTextAttributes = [.foregroundColor: UIColor(red: 0.541, green: 0.627, blue: 0.741, alpha: 1)]
            item.selected.iconColor = cyan
            item.selected.titleTextAttributes = [.foregroundColor: cyan]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        UINavigationBar.appearance().tintColor = cyan
        UISwitch.appearance().onTintColor = UIColor(red: 0.122, green: 0.561, blue: 0.839, alpha: 1)

        UITableView.appearance().backgroundColor = .clear
        UICollectionView.appearance().backgroundColor = .clear
        UITextView.appearance().backgroundColor = .clear
        _ = card
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}