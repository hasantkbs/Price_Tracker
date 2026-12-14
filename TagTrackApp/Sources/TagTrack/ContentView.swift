import SwiftUI

struct ContentView: View {
    @ObservedObject private var langManager = LanguageManager.shared
    
    var body: some View {
        TabView {
            ProductsView()
                .tabItem {
                    Label("Products".localized(), systemImage: "tag.fill")
                }
            SettingsView()
                .tabItem {
                    Label("Settings".localized(), systemImage: "gearshape.fill")
                }
        }
    }
}
