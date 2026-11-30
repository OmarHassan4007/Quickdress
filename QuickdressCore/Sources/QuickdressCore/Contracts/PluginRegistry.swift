import Foundation

/// Holds every plug-in and returns the ones that implement a contract, in priority order.
/// The core asks the registry; it never names a plug-in.
@MainActor
public final class PluginRegistry {
    public enum Order: Sendable {
        /// Context sources and recommenders: the highest priority is tried first.
        case highestFirst
        /// Filters: the lowest priority number runs first.
        case lowestFirst
    }

    public enum RegistryError: Error, Equatable, Sendable {
        case duplicateID(String)
        /// A contract that needs exactly one plug-in has none.
        case missing(String)
        /// A contract that needs exactly one plug-in has several.
        case ambiguous(String, count: Int)
    }

    private var all: [any Plugin] = []

    public init() {}

    public func register(_ plugin: any Plugin) throws {
        guard !all.contains(where: { $0.id == plugin.id }) else {
            throw RegistryError.duplicateID(plugin.id)
        }
        all.append(plugin)
    }

    /// Every plug-in that implements `type`, sorted by priority.
    /// Plug-ins with the same priority keep the order they were registered in.
    public func plugins<T>(_ type: T.Type, order: Order = .highestFirst) -> [T] {
        let matching = all.enumerated().filter { $0.element is T }
        let sorted = matching.sorted { a, b in
            let (pa, pb) = (a.element.priority, b.element.priority)
            if pa != pb {
                return order == .highestFirst ? pa > pb : pa < pb
            }
            return a.offset < b.offset
        }
        return sorted.compactMap { $0.element as? T }
    }

    /// Like `plugins`, keeping only those that say they are available.
    public func available<T>(
        _ type: T.Type,
        order: Order = .highestFirst,
        where isAvailable: (T) async -> Bool
    ) async -> [T] {
        var result: [T] = []
        for plugin in plugins(type, order: order) {
            if await isAvailable(plugin) {
                result.append(plugin)
            }
        }
        return result
    }

    /// For contracts that need exactly one plug-in, such as the stores.
    public func requireOne<T>(_ type: T.Type) throws -> T {
        let found = plugins(type)
        guard let first = found.first else {
            throw RegistryError.missing(String(describing: type))
        }
        guard found.count == 1 else {
            throw RegistryError.ambiguous(String(describing: type), count: found.count)
        }
        return first
    }

    /// The image sources the Add item sheet shows, in registration order.
    public var imageSources: [any ImageSource] {
        plugins(ImageSource.self).filter { $0.isAvailable }
    }
}
