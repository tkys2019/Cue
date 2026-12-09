import Foundation
import Combine
import WidgetKit

@MainActor
final class CueStore: ObservableObject {
    @Published private(set) var cues: [CueItem] = []

    private let defaults: UserDefaults
    private let legacyDefaults: UserDefaults
    private let reloadWidget: () -> Void

    init(
        defaults: UserDefaults = UserDefaults(suiteName: "group.com.takayashou.cue") ?? .standard,
        legacyDefaults: UserDefaults = .standard,
        reloadWidget: @escaping () -> Void = {
            WidgetCenter.shared.reloadTimelines(ofKind: "CueWidget")
        }
    ) {
        self.defaults = defaults
        self.legacyDefaults = legacyDefaults
        self.reloadWidget = reloadWidget
    }

    func load() {
        migrateFromStandardDefaults()
        cues = readSavedCues()
    }

    func add(_ text: String) {
        // Read before each mutation, as before, to preserve other saved changes.
        var saved = readSavedCues()
        saved.append(CueItem(text: text))
        save(saved)
    }

    // Adds a Cue captured on Apple Watch, keeping its ID. A Cue already saved is ignored.
    func receive(_ cue: CueItem) {
        var saved = readSavedCues()
        guard !saved.contains(where: { $0.id == cue.id }) else { return }
        // Place it by creation time, so a late delivery is not shown as the newest.
        let date = cue.createdAt ?? .distantPast
        let index = saved.firstIndex { ($0.createdAt ?? .distantPast) > date } ?? saved.endIndex
        saved.insert(cue, at: index)
        save(saved)
    }

    func delete(_ cue: CueItem) {
        var saved = readSavedCues()
        saved.removeAll { $0.id == cue.id }
        save(saved)
    }

    func update(_ cue: CueItem, text: String) {
        var saved = readSavedCues()
        guard let index = saved.firstIndex(where: { $0.id == cue.id }) else { return }
        saved[index] = CueItem(id: cue.id, text: text, createdAt: saved[index].createdAt)
        save(saved)
    }

    private func save(_ saved: [CueItem]) {
        if let data = try? JSONEncoder().encode(saved) {
            CueStorage.preserveUnreadable(in: defaults)
            defaults.set(data, forKey: CueStorage.key)
        }
        reloadWidget()
        cues = saved
    }

    private func readSavedCues() -> [CueItem] {
        guard let data = defaults.data(forKey: "cues"),
              let saved = try? JSONDecoder().decode([CueItem].self, from: data) else {
            return []
        }
        return saved
    }

    private func migrateFromStandardDefaults() {
        // Copy bytes only when the destination is absent; retain the old data.
        guard defaults.data(forKey: "cues") == nil,
              let oldData = legacyDefaults.data(forKey: "cues") else { return }
        defaults.set(oldData, forKey: "cues")
        reloadWidget()
    }
}
