import XCTest
@testable import PackRepeat

final class CrossPackingTests: XCTestCase {
    func testDifferentChildSizesStayWithTheirOwner() throws {
        var mia = Member(name: "Mia")
        mia.firstNight = minimum(.top, size: "110")
        var leo = Member(name: "Leo")
        leo.firstNight = minimum(.top, size: "130")
        var trip = fixture(members: [mia, leo])
        let checked = trip.bags[0].id
        let carryOn = trip.bags[1].id
        let leoTop = garment(.top, in: carryOn, owner: leo.id, size: "130")
        let miaTop = garment(.top, in: checked, owner: mia.id, size: "110")
        trip.items = [leoTop, miaTop]

        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.first?.shortages,
                       [NightShortage(travelerID: mia.id, kind: .top, size: "110", count: 1)])
        XCTAssertEqual(draft.moves, [CrossPackMove(itemID: miaTop.id, from: checked, to: carryOn, count: 1, memberID: mia.id)])
        XCTAssertEqual(draft.after.first?.shortages, [])
        XCTAssertTrue(draft.provenBest)

        trip.items.removeLast()
        let noMatchingSize = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(noMatchingSize.after.first?.shortages.first?.travelerID, mia.id)
        XCTAssertTrue(noMatchingSize.moves.isEmpty)
    }

    func testSharedItemIsAssignedOnceAcrossTravelers() {
        var mia = Member(name: "Mia")
        mia.firstNight = minimum(.socks)
        var leo = Member(name: "Leo")
        leo.firstNight = minimum(.socks)
        var trip = fixture(members: [mia, leo])
        trip.items = [garment(.socks, in: trip.bags[1].id)]

        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.first?.missing, 1)
        XCTAssertEqual(draft.after.first?.missing, 1)
        XCTAssertTrue(draft.moves.isEmpty)
    }

    func testRecommendedMoveHelpsTheMostExposedTravelerFirst() {
        var mia = Member(name: "Mia")
        mia.firstNight = NightGarment.allCases.map { NightMinimum(kind: $0, count: $0 == .top || $0 == .socks ? 1 : 0) }
        var leo = Member(name: "Leo")
        leo.firstNight = minimum(.top)
        var trip = fixture(members: [mia, leo])
        trip.items = [garment(.top, in: trip.id)]

        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.moved, 1)
        XCTAssertEqual(draft.before.first?.missing, 3)
        XCTAssertEqual(draft.after.first?.shortages,
                       [NightShortage(travelerID: mia.id, kind: .socks, size: "", count: 1),
                        NightShortage(travelerID: leo.id, kind: .top, size: "", count: 1)])
    }

    func testSizedSharedClothingCanOnlyCoverAMatchingTraveler() {
        var mia = Member(name: "Mia")
        mia.firstNight = minimum(.top, size: "110")
        var leo = Member(name: "Leo")
        leo.firstNight = minimum(.top, size: "130")
        var trip = fixture(members: [mia, leo])
        trip.items = [garment(.top, in: trip.bags[1].id, size: "130")]

        let scenario = CrossPackProblem(trip: trip).simulate().first
        XCTAssertEqual(scenario?.shortages.map(\.travelerID), [mia.id])
    }

    func testOneItemCanSplitItsPiecesByBagAndMember() throws {
        var mia = Member(name: "Mia")
        mia.firstNight = minimum(.top)
        var leo = Member(name: "Leo")
        leo.firstNight = minimum(.top)
        var trip = fixture(members: [mia, leo])
        let carryOn = trip.bags[1].id
        var shirts = garment(.top, in: trip.id, count: 3)
        shirts.bagContents = [BagQuantity(bagID: trip.id, count: 2, memberID: mia.id),
                              BagQuantity(bagID: carryOn, count: 1, memberID: leo.id)]
        trip.items = [shirts]

        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.first?.shortages.map(\.travelerID), [mia.id])
        XCTAssertEqual(draft.moves.count, 1)
        XCTAssertEqual(draft.moves.first?.memberID, mia.id)
        XCTAssertEqual(draft.after.first?.missing, 0)

        var state = PackingState(current: trip)
        try state.adoptCrossPacking(draft, preparedFor: trip)
        let saved = try XCTUnwrap(state.current?.items.first?.bagContents)
        XCTAssertTrue(saved.contains(BagQuantity(bagID: trip.id, count: 1, memberID: mia.id)))
        XCTAssertTrue(saved.contains(BagQuantity(bagID: carryOn, count: 1, memberID: mia.id)))
        XCTAssertTrue(saved.contains(BagQuantity(bagID: carryOn, count: 1, memberID: leo.id)))
    }

    func testOnlyCheckedBagLeavesNoPlaceToMove() {
        var trip = fixture(carryOn: false)
        trip.items = [garment(.top, in: trip.id, count: 2)]
        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.first?.missing, 1)
        XCTAssertEqual(draft.after, draft.before)
        XCTAssertTrue(draft.moves.isEmpty)
    }

    func testCarryOnWorksWhenNoOtherCheckedBagRemains() {
        var trip = fixture()
        trip.items = [garment(.top, in: trip.id, count: 2)]
        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.count, 1)
        XCTAssertEqual(draft.moved, 1)
        XCTAssertEqual(draft.after.first?.missing, 0)
    }

    func testLockedItemIsNeverMovedAndPartialPlanReportsRemainingGap() throws {
        var trip = fixture()
        trip.soloFirstNight = NightGarment.allCases.map { NightMinimum(kind: $0, count: $0 == .top || $0 == .socks ? 1 : 0) }
        var locked = garment(.top, in: trip.id)
        locked.bagLocked = true
        let movable = garment(.socks, in: trip.id)
        trip.items = [locked, movable]

        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.before.first?.missing, 2)
        XCTAssertEqual(draft.moves.map(\.itemID), [movable.id])
        XCTAssertEqual(draft.after.first?.shortages,
                       [NightShortage(travelerID: trip.id, kind: .top, size: "", count: 1)])
        XCTAssertNil(draft.changes[locked.id])
        XCTAssertTrue(draft.provenBest)

        trip.items.removeLast()
        let lockedOnly = CrossPackProblem(trip: trip).draft()
        XCTAssertTrue(lockedOnly.moves.isEmpty)
        XCTAssertEqual(lockedOnly.after, lockedOnly.before)
    }

    func testTwoCheckedBagsUseOneMoveAndPreserveTotalQuantity() throws {
        var trip = fixture(carryOn: false)
        let remaining = TravelBag(name: "Second")
        trip.luggage = trip.bags + [remaining]
        var item = garment(.top, in: trip.id, count: 2)
        item.packedAt = .now
        trip.items = [item]
        let draft = CrossPackProblem(trip: trip).draft()
        XCTAssertEqual(draft.moved, 1)
        XCTAssertEqual(draft.after.map(\.missing), [0, 0])
        XCTAssertTrue(draft.provenBest)
        XCTAssertEqual(trip.contents(of: item), [BagQuantity(bagID: trip.id, count: 2)])

        var state = PackingState(current: trip)
        try state.adoptCrossPacking(draft, preparedFor: trip)
        let adopted = try XCTUnwrap(state.current?.items.first)
        XCTAssertEqual(adopted.quantity, 2)
        XCTAssertNil(adopted.packedAt)
        XCTAssertEqual(adopted.bagContents, [BagQuantity(bagID: trip.id, count: 1),
                                             BagQuantity(bagID: remaining.id, count: 1)])
        XCTAssertThrowsError(try state.adoptCrossPacking(draft, preparedFor: trip))
    }

    func testLegacyBackupGetsStableDefaultBagAndDefaults() throws {
        var state = PackingState()
        try state.open(saved: [], presets: [.weekend], days: 3, members: [Member(name: "Mia")],
                       automatic: false, pro: true)
        let encoded = try Backup.encode(state)
        let legacy = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        XCTAssertFalse(legacy.contains("\"luggage\""))
        XCTAssertFalse(legacy.contains("\"firstNight\""))
        XCTAssertFalse(legacy.contains("\"bagContents\""))
        let restored = try XCTUnwrap(Backup.decode(encoded).current)
        XCTAssertEqual(restored.id, state.current?.id)
        XCTAssertEqual(restored.bags, [TravelBag(id: restored.id)])
        let original = try XCTUnwrap(restored.items.first)
        XCTAssertEqual(restored.contents(of: original), [BagQuantity(bagID: restored.id, count: original.quantity)])

        let carryOn = TravelBag(name: "Daypack", kind: .carryOn)
        try state.saveBags(restored.bags + [carryOn], tripID: restored.id)
        try state.saveBagContents([BagQuantity(bagID: carryOn.id, count: 1)], itemID: original.id,
                                  quantity: original.quantity, kind: .top, size: "110", locked: true)
        let backup = try Backup.encode(state)
        XCTAssertEqual(try Backup.decode(backup), state)
        XCTAssertThrowsError(try state.saveBags(restored.bags, tripID: restored.id))
    }

    private func fixture(members: [Member] = [], carryOn: Bool = true) -> Trip {
        var trip = Trip(templates: [], items: [], members: members, days: 1, start: .now,
                        timeZoneID: "UTC", automatic: false)
        trip.soloFirstNight = minimum(.top)
        if carryOn { trip.luggage = trip.bags + [TravelBag(name: "Daypack", kind: .carryOn)] }
        return trip
    }

    private func minimum(_ garment: NightGarment, size: String = "") -> [NightMinimum] {
        NightGarment.allCases.map { NightMinimum(kind: $0, count: $0 == garment ? 1 : 0,
                                                size: $0 == garment ? size : "") }
    }

    private func garment(_ kind: NightGarment, in bag: UUID, owner: UUID? = nil,
                         size: String? = nil, count: Int = 1) -> TripItem {
        TripItem(spec: ItemSpec(name: kind.rawValue, category: .clothes, shared: owner == nil),
                 memberID: owner, quantity: count, bagContents: [BagQuantity(bagID: bag, count: count)],
                 nightKind: kind, clothingSize: size)
    }
}
