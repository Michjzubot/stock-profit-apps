import SwiftUI

@main
struct StockProfitMenuBarApp: App {
    @StateObject private var store = PortfolioStore()

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(store)
                .task {
                    await store.startIfNeeded()
                }
        } label: {
            Text(store.menuBarLabel)
                .monospacedDigit()
                .font(.system(size: 13, weight: .semibold, design: .rounded))
        }
        .menuBarExtraStyle(.window)
    }
}
