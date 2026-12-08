import AppsFlyerLib
import Foundation

// Kept in its own file: AppsFlyerLib's `Plugin` enum clashes with Segment's `Plugin` protocol when both modules are imported.
final class FakeReporter: NSObject, AdapterReporter {
    struct PluginInfo {
        let plugin: Plugin
        let version: String
        let additionalParams: [String: String]?
    }

    private(set) var events: [(name: String, values: [String: Any]?)] = []
    private(set) var pluginInfos: [PluginInfo] = []

    func reportEvent(name: String, values: [String: Any]?) {
        events.append((name, values))
    }

    func reportPluginInfo(plugin: Plugin, version: String, additionalParams: [String: String]?) {
        pluginInfos.append(PluginInfo(plugin: plugin, version: version, additionalParams: additionalParams))
    }
}
