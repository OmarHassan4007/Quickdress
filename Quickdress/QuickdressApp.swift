import SwiftUI
import QuickdressCore
import StoragePlugins
import CapturePlugins
import ContextPlugins
import FilterPlugins
import RecommenderPlugins

@main
struct QuickdressApp: App {
    enum AppTab: Hashable {
        case today, wardrobe
    }

    @State private var today: TodayViewModel
    @State private var settings: SettingsViewModel
    private let settingsManager: SettingsManager
    @State private var wardrobe: WardrobeViewModel
    @State private var addItem: AddItemFlow
    @State private var tab = AppTab.today

    init() {
        LaunchSignpost.begin()
        Theme.registerFonts()
        let bus = EventBus()
        do {
            var inMemory = false
            var sources: [any ImageSource] = [CameraSource(), PhotoLibrarySource()]
            var photoDirectory: URL?
            #if DEBUG
            if UITestSupport.isUITesting {
                inMemory = true
                sources = [UITestPhotoSource()]
                photoDirectory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("UITestPhotos-\(UUID().uuidString)")
            }
            #endif
            let items = try SwiftDataItemStore(container: SwiftDataItemStore.makeContainer(inMemory: inMemory))
            let photos = try FilePhotoStore(directory: photoDirectory)
            let registry = PluginRegistry()
            try registry.register(SeasonFilter())
            try registry.register(WeatherFilter())
            try registry.register(FormalityFilter())
            try registry.register(TransportComfortFilter())
            try registry.register(items)
            try registry.register(photos)
            for source in sources {
                try registry.register(source)
            }
            let manager = WardrobeManager(
                items: try registry.requireOne(ItemStore.self),
                photos: try registry.requireOne(PhotoStore.self),
                bus: bus
            )
            // Every source, including an unavailable camera: the add sheet shows it switched off.
            sources = registry.plugins(ImageSource.self)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-sampleWardrobe") {
                SampleWardrobe.addIfEmpty(to: manager)
            }
            if let path = UserDefaults.standard.string(forKey: "demoPhotos") {
                SampleWardrobe.addDemoIfEmpty(from: URL(fileURLWithPath: path), to: manager)
            }
            #endif
            try? manager.numberUnnumberedItems()
            // Part D: preferences are persisted locally across app launches. The UI tests keep
            // them in memory, like the wardrobe, so every test starts from the defaults.
            var preferencesStore: any PreferencesStore = UserDefaultsPreferencesStore()
            #if DEBUG
            if UITestSupport.isUITesting {
                preferencesStore = StandInPreferencesStore()
            }
            #endif
            try registry.register(preferencesStore)
            let preferences = try registry.requireOne(PreferencesStore.self)
            let settingsManager = SettingsManager(preferences: preferences, bus: bus)
            self.settingsManager = settingsManager
            // Context sources. Weather (FR-08): Open-Meteo is free with no key, and needs only a
            // rounded location. Calendar (FR-11): today's events, read on the phone, to judge
            // formality. Each asks for its permission on first use (NFR-07). The UI tests run
            // without them, so they stay offline and see no permission prompts.
            var usesContext = true
            #if DEBUG
            usesContext = !UITestSupport.isUITesting
            #endif
            if usesContext {
                try registry.register(OpenMeteoSource(location: CoreLocationProvider()))
                try registry.register(EventKitCalendarSource())
            }
            let contextBuilder = ContextBuilder(registry: registry, preferences: preferences, bus: bus)
            // The rule-based recommender is the last one asked, and also ranks the swap choices.
            // It is the only recommender until the Gemini one (FR-22) is registered.
            try registry.register(RuleBasedRecommender())
            let engine = OutfitEngine(
                registry: registry,
                items: try registry.requireOne(ItemStore.self),
                preferences: preferences,
                contextBuilder: contextBuilder,
                bus: bus
            )
            _today = State(initialValue: TodayViewModel(engine: engine, manager: manager, bus: bus))
            _settings = State(initialValue: SettingsViewModel(settings: settingsManager))
            _wardrobe = State(initialValue: WardrobeViewModel(manager: manager, bus: bus))
            _addItem = State(initialValue: AddItemFlow(sources: sources, manager: manager))
        } catch {
            fatalError("Quickdress could not open its storage: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                TodayView(model: today, addItem: addItem, settings: settings, settingsManager: settingsManager)
                    .tabItem { Label("Today", systemImage: "calendar") }
                    .tag(AppTab.today)
                    .toolbarBackground(Theme.ground, for: .tabBar)
                    .toolbarBackground(.visible, for: .tabBar)
                WardrobeView(model: wardrobe, addItem: addItem)
                    .tabItem { Label("Wardrobe", systemImage: "hanger") }
                    .tag(AppTab.wardrobe)
                    .toolbarBackground(Theme.ground, for: .tabBar)
                    .toolbarBackground(.visible, for: .tabBar)
            }
                .sheet(isPresented: $addItem.isSheetPresented, onDismiss: addItem.sheetDidDismiss) {
                    AddItemSheet(flow: addItem)
                }
                .fullScreenCover(item: $addItem.checkIn) { checkIn in
                    CheckInView(
                        model: checkIn,
                        onRetake: addItem.retake,
                        onFinish: addItem.finish
                    )
                }
                .alert("This photo can't be used", isPresented: Binding(
                    get: { addItem.errorMessage != nil },
                    set: { if !$0 { addItem.errorMessage = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Try another photo.")
                }
                .tint(Theme.ink)
        }
    }
}
