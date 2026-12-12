import SwiftUI

@main
struct Mozika8App: App {
    @StateObject private var store = Store.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(
                    store.theme == "light" ? .light :
                    store.theme == "dark" ? .dark : nil
                )
        }
    }
}
