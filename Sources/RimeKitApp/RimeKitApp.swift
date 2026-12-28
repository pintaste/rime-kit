import AppKit
import SwiftUI

@main
struct RimeKitApp: App {
    @State private var viewModel = AppViewModel()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("RimeKit") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 700)
        .commands {
            CommandGroup(replacing: .saveItem) {
                Button("保存外观") {
                    viewModel.clampNumericFields()
                    Task { await viewModel.saveAppearance() }
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!viewModel.canSaveAppearance)
            }

            CommandGroup(after: .toolbar) {
                Button("重新检测配置") {
                    Task { await viewModel.reloadFromDisk(showFeedback: true) }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isBusy)
            }
        }
    }
}
