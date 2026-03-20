import SwiftUI

@main
struct HRVApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        MeasurementView()
    }
}
