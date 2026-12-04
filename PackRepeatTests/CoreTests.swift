import XCTest
import CoreImage
@testable import PackRepeat

final class CoreTests: XCTestCase {
    func testPresetsAndOpeningOrdinaryTrip() throws {
        XCTAssertEqual(Preset.allCases.count, 11)
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 3, automatic: false, pro: false)
        let trip = try XCTUnwrap(state.current)
        XCTAssertEqual(trip.days, 3)
        XCTAssertEqual(trip.templates.first?.id, state.templates.first?.id)
        XCTAssertEqual(trip.items.first { $0.spec.standard == .socks }?.quantity, 1)
        XCTAssertTrue(state.previews.available(.quantities))
        XCTAssertThrowsError(try state.open(saved: [], presets: [.beach], days: 1, automatic: false, pro: false))
    }

    func testQuantityRulesAndManualOverride() throws {
        for (days, shirts) in [(1, 1), (3, 2), (10, 5)] {
            var state = PackingState()
            try state.open(saved: [], presets: [.weekend], days: days, automatic: true, pro: false)
            XCTAssertEqual(state.current?.items.first { $0.spec.standard == .shirts }?.quantity, shirts)
            XCTAssertEqual(state.current?.items.first { $0.spec.standard == .socks }?.quantity, days)
            let socks = try XCTUnwrap(state.current?.items.first { $0.spec.standard == .socks })
            try state.setQuantity(socks.id, quantity: 8)
            try state.setPacked(socks.id, date: .now)
            try state.editTrip(name: "", destination: "", days: 7, start: .now, zone: .current)
            XCTAssertEqual(state.current?.items.first { $0.id == socks.id }?.quantity, 8)
            XCTAssertNotNil(state.current?.items.first { $0.id == socks.id }?.packedAt)
            XCTAssertEqual(state.current?.items.first { $0.spec.standard == .shirts }?.quantity, 4)
        }
    }

    func testMergeWithFamilyAndWritesOnlyToSelectedSource() throws {
        var state = PackingState()
        let members = [Member(name: "Alex"), Member(name: "Kai")]
        try state.open(saved: [], presets: [.business, .beach], days: 3, members: members, automatic: true, pro: false)
        let trip = try XCTUnwrap(state.current)
        let chargers = trip.items.filter { $0.spec.standard == .charger }
        XCTAssertEqual(chargers.count, 1)
        let charger = try XCTUnwrap(chargers.first)
        XCTAssertEqual(charger.sources.count, 2)
        XCTAssertNil(charger.memberID)
        XCTAssertEqual(trip.items.filter { $0.spec.standard == .socks }.count, 2)
        let swimsuit = try XCTUnwrap(trip.items.first { $0.spec.standard == .swimsuit })
        let business = try XCTUnwrap(state.templates.first { $0.preset == .business })
        let beach = try XCTUnwrap(state.templates.first { $0.preset == .beach })
        XCTAssertEqual(state.reviewTargets(for: swimsuit).map(\.id), [beach.id])
        XCTAssertThrowsError(try state.review(item: swimsuit, targetID: business.id, action: .optional))
        try state.review(item: swimsuit, targetID: beach.id, action: .optional)
        XCTAssertEqual(state.templates.first { $0.id == beach.id }?.items.first { $0.spec.standard == .swimsuit }?.state, .optional)
        XCTAssertEqual(state.templates.first { $0.id == business.id }, business)
        XCTAssertEqual(state.current?.items, trip.items)
        try state.review(item: charger, targetID: business.id, action: .remove)
        XCTAssertEqual(state.templates.first { $0.id == business.id }?.items.first { $0.spec.standard == .charger }?.state, .removed)
        XCTAssertEqual(state.templates.first { $0.id == beach.id }?.items.first { $0.spec.standard == .charger }?.state, .required)
    }

    func testMergeRespectsUnitsAndKeepsMaximumOnChangingDays() throws {
        let charger = StandardItem.charger.spec
        var perDay = charger
        perDay.rule = .daily
        var fixed = charger
        fixed.quantity = 5
        var otherUnit = charger
        otherUnit.unit = .set
        let a = Template(name: "A", items: [TemplateItem(spec: perDay)])
        let b = Template(name: "B", items: [TemplateItem(spec: fixed), TemplateItem(spec: otherUnit)])
        var state = PackingState()
        try state.addTemplate(a, pro: false)
        try state.addTemplate(b, pro: false)
        try state.open(saved: [a.id, b.id], days: 3, automatic: true, pro: false)
        XCTAssertEqual(state.current?.items.map(\.quantity), [5, 1])
        try state.editTrip(name: "", destination: "", days: 8, start: .now, zone: .current)
        XCTAssertEqual(state.current?.items.map(\.quantity), [8, 1])
    }

    func testForgotUnusedUndoAndArchiveSnapshot() throws {
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 3, automatic: false, pro: false)
        let templateID = try XCTUnwrap(state.templates.first?.id)
        let socks = try XCTUnwrap(state.current?.items.first { $0.spec.standard == .socks })
        let label = ItemSpec(name: "Umbrella")
        try state.setPacked(socks.id, date: .now)
        XCTAssertEqual(state.current?.packed, 1)
        try state.setPacked(socks.id, date: nil)
        XCTAssertEqual(state.current?.packed, 0)
        try state.setPacked(socks.id, date: .now)
        try state.review(item: nil, newSpec: label, targetID: templateID, action: .forgot)
        try state.review(item: nil, newSpec: label, targetID: templateID, action: .forgot)
        try state.review(item: socks, targetID: templateID, action: .optional)
        XCTAssertEqual(state.current?.events.count, 2)
        try state.undoReview()
        XCTAssertEqual(state.templates.first?.items.first { $0.spec.standard == .socks }?.state, .required)
        try state.review(item: socks, targetID: templateID, action: .remove)
        let archive = try state.archive(reviewed: true)
        XCTAssertEqual(archive.packed, 1)
        XCTAssertEqual(state.topForgotten().first?.count, 1)
        try state.open(saved: [templateID], days: 1, automatic: false, pro: false)
        XCTAssertTrue(state.current?.items.contains { $0.spec == label } == true)
        XCTAssertFalse(state.current?.items.contains { $0.spec.standard == .socks } == true)
        XCTAssertEqual(state.history.first?.items, archive.items)
    }

    func testUndoKeepsNewerEdits() throws {
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 1, automatic: false, pro: false)
        let item = try XCTUnwrap(state.current?.items.first)
        let source = try XCTUnwrap(item.sources.first)
        try state.review(item: item, targetID: source.templateID, action: .optional)
        state.templates[0].items[0].revision = UUID()
        state.templates[0].items[0].spec.quantity = 8
        XCTAssertThrowsError(try state.undoReview()) { XCTAssertEqual($0 as? PackError, .conflict) }
        XCTAssertEqual(state.templates[0].items[0].spec.quantity, 8)
    }

    func testCodeRoundTripWhitelistAndDuplicate() throws {
        let code = try PackingCode(template: Preset.camping.template())
        let raw = try code.encoded()
        let decoded = try PackingCode.decode(raw)
        XCTAssertEqual(try decoded.encoded(), raw)
        XCTAssertEqual(decoded.payload.items.map(\.spec), Preset.camping.template().activeItems.map(\.spec))
        XCTAssertThrowsError(try PackingCode.decode("PK2:" + String(raw.dropFirst(4))))
        XCTAssertThrowsError(try PackingCode.decode("PK1:!!!"))
        let data = try XCTUnwrap(Data(base64Encoded: String(raw.dropFirst(4))))
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["extra"] = "not allowed"
        let malformed = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try PackingCode.decode("PK1:" + malformed.base64EncodedString()))
        object.removeValue(forKey: "extra")
        object["checksum"] = "incorrect"
        let corrupt = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try PackingCode.decode("PK1:" + corrupt.base64EncodedString()))
        object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var payload = try XCTUnwrap(object["payload"] as? [String: Any])
        var items = try XCTUnwrap(payload["items"] as? [[String: Any]])
        var spec = try XCTUnwrap(items[0]["spec"] as? [String: Any])
        spec["memberName"] = "Private"
        items[0]["spec"] = spec
        payload["items"] = items
        object["payload"] = payload
        let privateField = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try PackingCode.decode("PK1:" + privateField.base64EncodedString()))
        var state = PackingState()
        try decoded.apply(to: &state, merging: nil, pro: false)
        XCTAssertEqual(state.templates.first?.title, Preset.camping.title)
        XCTAssertThrowsError(try decoded.apply(to: &state, merging: nil, pro: false))
    }

    func testFreeTemplateLimitAndArchivedSlot() throws {
        var state = PackingState()
        let first = Preset.weekend.template()
        try state.addTemplate(first, pro: false)
        try state.addTemplate(Preset.beach.template(), pro: false)
        XCTAssertThrowsError(try state.addTemplate(Preset.kids.template(), pro: false)) {
            XCTAssertEqual($0 as? PackError, .premium)
        }
        try state.setArchived(first.id, archived: true, pro: false)
        try state.addTemplate(Preset.kids.template(), pro: false)
        XCTAssertThrowsError(try state.setArchived(first.id, archived: false, pro: false))
        try state.setArchived(first.id, archived: false, pro: true)
        XCTAssertEqual(state.enabled.count, 3)
    }

    func testPreviewConsumedOnlyAfterSuccessAndIndependent() throws {
        var state = PackingState()
        XCTAssertThrowsError(try state.open(saved: [], presets: [.weekend], days: 0, automatic: true, pro: false))
        XCTAssertTrue(state.previews.available(.quantities))
        XCTAssertFalse(state.previews.complete(.reminder, succeeded: false))
        XCTAssertTrue(state.previews.available(.reminder))
        XCTAssertTrue(try state.statistics(pro: false).isEmpty)
        XCTAssertTrue(state.previews.available(.statistics))
        try state.open(saved: [], presets: [.weekend], days: 3, automatic: true, pro: false)
        XCTAssertFalse(state.previews.available(.quantities))
        XCTAssertTrue(state.previews.available(.merge))
        let item = try XCTUnwrap(state.current?.items.first)
        let targetID = try XCTUnwrap(state.templates.first?.id)
        try state.review(item: item, targetID: targetID, action: .forgot)
        try state.archive(reviewed: true)
        XCTAssertThrowsError(try state.open(saved: [targetID], days: 7, automatic: true, pro: false))
        let preview = try state.statistics(pro: false)
        XCTAssertFalse(preview.isEmpty)
        XCTAssertFalse(state.previews.available(.statistics))
        XCTAssertEqual(try state.statistics(pro: false), preview)
        try state.open(saved: [targetID], days: 7, automatic: false, pro: false)
    }

    func testBackupAndReminderDateAcrossYearBoundary() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9)))
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 2, automatic: false, pro: false, start: start, zone: zone)
        let date = try XCTUnwrap(state.current?.reminderDate)
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day, .hour], from: date),
                       DateComponents(year: 2026, month: 12, day: 31, hour: 20))
        XCTAssertEqual(try Backup.decode(Backup.encode(state)), state)
        XCTAssertThrowsError(try Backup.decode(Data("{}".utf8)))
    }

    @MainActor
    func testShareCardResolutionAndQRCode() throws {
        let row = ShareRow(id: UUID(), name: "Socks", count: 3, packed: true)
        let image = try XCTUnwrap(ShareArtwork.render(rows: [row], milestone: false))
        XCTAssertEqual(image.cgImage?.width, 1080)
        XCTAssertEqual(image.cgImage?.height, 1350)
        let qr = try XCTUnwrap(ShareArtwork.qr(for: StoreLink.url)?.cgImage)
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                               options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let feature = detector.features(in: CIImage(cgImage: qr)).first as? CIQRCodeFeature
        XCTAssertEqual(feature?.messageString, StoreLink.url.absoluteString)
    }
}
