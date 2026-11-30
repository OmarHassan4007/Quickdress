import SwiftUI
import QuickdressCore
import StoragePlugins
import CapturePlugins

@main
struct QuickdressApp: App {
    @State private var wardrobe: WardrobeViewModel
    @State private var addItem: AddItemFlow

    init() {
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
            _wardrobe = State(initialValue: WardrobeViewModel(manager: manager, bus: bus))
            _addItem = State(initialValue: AddItemFlow(sources: sources, manager: manager))
        } catch {
            fatalError("Quickdress could not open its storage: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            WardrobeView(model: wardrobe, addItem: addItem)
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
                // The ticket look is designed for light mode only so far; dark variants come in Sprint 2.
                .preferredColorScheme(.light)
        }
    }
}
