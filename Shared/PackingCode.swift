import CryptoKit
import Foundation

struct CodeItem: Codable {
    var spec: ItemSpec
    var optional: Bool
}

struct CodePayload: Codable {
    var v = 1
    var name: String
    var items: [CodeItem]

    var valid: Bool {
        v == 1 && name.validLabel && (1...PackingState.maxItems).contains(items.count)
        && items.allSatisfy { $0.spec.isValid }
    }
}

struct PackingCode {
    static let maximum = 100_000
    var payload: CodePayload
    var checksum: String

    init(template: Template) throws {
        payload = CodePayload(name: template.title, items: template.activeItems.map {
            CodeItem(spec: $0.spec, optional: $0.state == .optional)
        })
        checksum = try Self.fingerprint(payload)
        guard payload.valid else { throw PackError.invalid }
    }

    private static func data<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    private static func fingerprint(_ payload: CodePayload) throws -> String {
        try SHA256.hash(data: data(payload)).map { String(format: "%02x", Int($0)) }.joined()
    }

    func encoded() throws -> String {
        "PK1:" + (try Self.data(Envelope(payload: payload, checksum: checksum))).base64EncodedString()
    }

    private struct Envelope: Codable {
        var payload: CodePayload
        var checksum: String
    }

    static func decode(_ raw: String) throws -> PackingCode {
        let code = raw.trimmed
        guard code.utf8.count <= maximum, code.hasPrefix("PK1:"),
              let data = Data(base64Encoded: String(code.dropFirst(4))),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(root.keys) == ["payload", "checksum"],
              let payload = root["payload"] as? [String: Any],
              Set(payload.keys) == ["v", "name", "items"],
              let items = payload["items"] as? [[String: Any]], items.count <= PackingState.maxItems,
              items.allSatisfy(allowedItem),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data), envelope.payload.valid,
              envelope.checksum == (try? fingerprint(envelope.payload)) else { throw PackError.invalid }
        return PackingCode(payload: envelope.payload, checksum: envelope.checksum)
    }

    private init(payload: CodePayload, checksum: String) {
        self.payload = payload
        self.checksum = checksum
    }

    private static func allowedItem(_ entry: [String: Any]) -> Bool {
        guard Set(entry.keys) == ["spec", "optional"], let spec = entry["spec"] as? [String: Any] else { return false }
        let required: Set<String> = ["name", "category", "quantity", "rule", "unit", "shared"]
        let keys = Set(spec.keys)
        return keys == required || keys == required.union(["standard"])
    }

    func apply(to state: inout PackingState, merging target: UUID?, pro: Bool) throws {
        guard !state.templates.contains(where: { $0.importedFingerprint == checksum }),
              !(state.importedCodes ?? []).contains(checksum) else { throw PackError.duplicate }
        let items = payload.items.map { TemplateItem(spec: $0.spec, state: $0.optional ? .optional : .required) }
        if let target {
            guard let i = state.templates.firstIndex(where: { $0.id == target && !$0.archived }) else { throw PackError.invalid }
            var active = state.templates[i].items
            for item in items {
                if let index = active.firstIndex(where: { $0.spec.key == item.spec.key && $0.spec.unit == item.spec.unit }) {
                    if active[index].state == .removed {
                        active[index].spec = item.spec
                        active[index].state = item.state
                        active[index].revision = UUID()
                    }
                } else {
                    active.append(item)
                }
            }
            guard active.count <= PackingState.maxItems else { throw PackError.invalid }
            state.templates[i].items = active
        } else {
            try state.addTemplate(Template(name: payload.name, items: items, importedFingerprint: checksum), pro: pro)
        }
        state.importedCodes = (state.importedCodes ?? []).union([checksum])
    }
}
