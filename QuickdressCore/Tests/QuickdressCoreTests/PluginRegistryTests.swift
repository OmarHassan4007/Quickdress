import XCTest
import QuickdressCore

@MainActor
final class PluginRegistryTests: XCTestCase {
    private func ids(_ plugins: [FakeContractPlugin]) -> [String] {
        plugins.map(\.id)
    }

    func testHighestPriorityComesFirst() throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "low", priority: 0))
        try registry.register(FakeContractPlugin(id: "high", priority: 100))
        try registry.register(FakeContractPlugin(id: "mid", priority: 50))

        XCTAssertEqual(ids(registry.plugins(FakeContractPlugin.self)), ["high", "mid", "low"])
    }

    func testLowestFirstOrderIsForFilters() throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "b", priority: 20))
        try registry.register(FakeContractPlugin(id: "a", priority: 10))
        try registry.register(FakeContractPlugin(id: "c", priority: 30))

        XCTAssertEqual(ids(registry.plugins(FakeContractPlugin.self, order: .lowestFirst)), ["a", "b", "c"])
    }

    func testEqualPrioritiesKeepRegistrationOrder() throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "first"))
        try registry.register(FakeContractPlugin(id: "second"))
        try registry.register(FakeContractPlugin(id: "third"))

        XCTAssertEqual(ids(registry.plugins(FakeContractPlugin.self)), ["first", "second", "third"])
        XCTAssertEqual(ids(registry.plugins(FakeContractPlugin.self, order: .lowestFirst)), ["first", "second", "third"])
    }

    func testOnlyPluginsOfTheRequestedContractAreReturned() throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "match"))
        try registry.register(FakePlugin(id: "other"))
        try registry.register(InMemoryItemStore())

        XCTAssertEqual(ids(registry.plugins(FakeContractPlugin.self)), ["match"])
        XCTAssertEqual(registry.plugins(FakeContract.self).count, 1)
    }

    func testAvailableDropsPluginsThatSayNo() async throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "off", priority: 100, available: false))
        try registry.register(FakeContractPlugin(id: "on", priority: 10))

        let found = await registry.available(FakeContractPlugin.self) { $0.available }

        XCTAssertEqual(ids(found), ["on"])
    }

    func testRegisteringTheSameIDTwiceThrows() throws {
        let registry = PluginRegistry()
        try registry.register(FakePlugin(id: "same"))

        XCTAssertThrowsError(try registry.register(FakePlugin(id: "same"))) { error in
            XCTAssertEqual(error as? PluginRegistry.RegistryError, .duplicateID("same"))
        }
    }

    func testRequireOneReturnsTheOnlyPlugin() throws {
        let registry = PluginRegistry()
        let store = InMemoryItemStore()
        try registry.register(store)

        XCTAssertEqual(try registry.requireOne(ItemStore.self).id, store.id)
    }

    func testRequireOneFailsWhenNoneIsRegistered() {
        let registry = PluginRegistry()

        XCTAssertThrowsError(try registry.requireOne(ItemStore.self)) { error in
            XCTAssertEqual(error as? PluginRegistry.RegistryError, .missing("ItemStore"))
        }
    }

    func testRequireOneFailsWhenSeveralAreRegistered() throws {
        let registry = PluginRegistry()
        try registry.register(FakeContractPlugin(id: "a"))
        try registry.register(FakeContractPlugin(id: "b"))

        XCTAssertThrowsError(try registry.requireOne(FakeContractPlugin.self)) { error in
            XCTAssertEqual(error as? PluginRegistry.RegistryError, .ambiguous("FakeContractPlugin", count: 2))
        }
    }

    func testFakeRecommenderOutranksLowerPriorityOne() async throws {
        let registry = PluginRegistry()
        let outfit = Outfit(date: .now, pieces: [:])
        try registry.register(FakeRecommender(id: "rules", priority: 0, result: .success(outfit)))
        try registry.register(FakeRecommender(id: "fake", priority: 200, result: .success(outfit)))

        let environment = RecommenderEnvironment(isOnline: true, aiConsent: true)
        let found = await registry.available(Recommender.self) { await $0.isAvailable(environment) }

        XCTAssertEqual(found.map(\.id), ["fake", "rules"])
    }
}
