import SwiftUI

@main
struct ThumbArcApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [.orange.opacity(0.35), .teal.opacity(0.45)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("Thumb Arc").font(.largeTitle.bold())
                Text("1. Open Settings, then General, Keyboard, Keyboards, Add New Keyboard, and choose Thumb Arc.\n2. Tap the box below and hold the globe key to switch to Thumb Arc.\n3. Drag the blue dots, or sweep both thumbs together, to place the two halves.")
                TextEditor(text: $text)
                    .font(.title3)
                    .focused($focused)
                    .accessibilityIdentifier("editor")
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Text("Flick a vowel up for á é í ó ú, further up for ő ű, down for ö ü, or hold it and slide. Slide along the space bar to move the cursor.")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(24)
        }
        .ignoresSafeArea(.keyboard)
    }
}
