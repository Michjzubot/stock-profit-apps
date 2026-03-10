import SwiftUI

@main
struct StockProfitWidgetIOSApp: App {
    @StateObject private var store = PortfolioStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    await store.refresh()
                }
        }
    }
}
