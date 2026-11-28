import SwiftUI
import SwiftData
import AppKit

@main
struct MiaoUApp: App {
    private let container: ModelContainer
    @StateObject private var store: AppStore
    @StateObject private var backend = BackendManager()

    init() {
        do {
            let container = try ModelContainer(for: NoteRecord.self, RewriteVersion.self)
            self.container = container
            _store = StateObject(wrappedValue: AppStore(modelContext: ModelContext(container)))
        } catch {
            fatalError("无法初始化妙语本地数据库：\(error.localizedDescription)")
        }
    }

    var body: some Scene {
        WindowGroup("妙语") {
            RootView()
                .environmentObject(store)
                .environmentObject(backend)
                .modelContainer(container)
        }
        .defaultSize(width: 1120, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建记录") { store.newRecord() }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(replacing: .appInfo) {
                Button("关于妙语") { store.isShowingAbout = true }
            }
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { store.isShowingSettings = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandMenu("记录") {
                Button(store.selectedRecord?.latestVersion == nil ? "生成妙语" : "重新生成") {
                    if let record = store.selectedRecord { store.beginGeneration(for: record) }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(store.selectedRecord == nil || store.selectedRecord.map { store.generatingIDs.contains($0.id) } == true)

                Button("取消生成") {
                    if let record = store.selectedRecord { store.cancelGeneration(for: record) }
                }
                .disabled(store.selectedRecord == nil || store.selectedRecord.map { !store.generatingIDs.contains($0.id) } == true)
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var backend: BackendManager
    @State private var isShowingKeySetup = false

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 350)
        } detail: {
            WorkspaceView()
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 820, minHeight: 560)
        .background(MiaoColors.window)
        .tint(MiaoColors.accent)
        .sheet(isPresented: $store.isShowingSettings) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(backend)
        }
        .sheet(isPresented: $isShowingKeySetup) {
            KeySetupView()
                .environmentObject(backend)
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingAbout) {
            AboutView()
        }
        .alert("妙语", isPresented: Binding(
            get: { store.alertMessage != nil },
            set: { if !$0 { store.alertMessage = nil } }
        )) {
            Button("好") { store.alertMessage = nil }
        } message: {
            Text(store.alertMessage ?? "")
        }
        .task {
            await prepareService()
        }
        .onChange(of: backend.status) { _, newValue in
            if case .running(let url) = newValue {
                store.applyAutomaticBackend(url)
                Task { await store.loadDefaultSystemPrompt() }
            }
        }
        .onAppear {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    private func prepareService() async {
        guard store.usesAutomaticBackend else { return }
        await backend.start()
        if case .running(let url) = backend.status {
            store.applyAutomaticBackend(url)
            await store.loadDefaultSystemPrompt()
        }
        if case .needsKey = backend.status {
            isShowingKeySetup = true
        }
    }
}
