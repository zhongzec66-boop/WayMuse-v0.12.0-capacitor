import SwiftUI

@main
struct WayMuseApp: App {
    @StateObject private var session = ChatSession()
    @StateObject private var store = StudentStore()

    var body: some Scene {
        WindowGroup {
            MainShell()
                .environmentObject(session)
                .environmentObject(store)
                .preferredColorScheme(.light)
                .tint(Color(red: 3.0 / 255, green: 111.0 / 255, blue: 59.0 / 255))
        }
    }
}