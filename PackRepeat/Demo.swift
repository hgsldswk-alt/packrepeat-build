import Foundation

enum Demo {
    static var state: PackingState {
        var state = PackingState()
        do {
            for standard in [[StandardItem.charger, .socks, .toothbrush], [.charger, .underwear, .medicine],
                             [.charger, .socks, .toothpaste], [.toothbrush, .idCard, .jacket]] {
                try state.open(saved: [], presets: [.weekend], days: 3, automatic: true, pro: true)
                for item in state.current?.items ?? [] where standard.contains(where: { $0 == item.spec.standard }) {
                    if let source = item.sources.first {
                        try state.review(item: item, targetID: source.templateID, action: .forgot)
                    }
                }
                try state.archive(reviewed: true)
            }

            var mia = Member(name: L.t("demo.child.mia"))
            mia.firstNight = NightMinimum.defaults.map {
                $0.kind == .top ? NightMinimum(kind: .top, size: "110") : $0
            }
            var leo = Member(name: L.t("demo.child.leo"))
            leo.firstNight = NightMinimum.defaults.map {
                $0.kind == .top ? NightMinimum(kind: .top, size: "130") : $0
            }
            try state.open(saved: [], presets: [.weekend, .business], days: 3, members: [mia, leo],
                           automatic: true, pro: true)
            guard let trip = state.current else { return state }
            state.current?.name = L.t("demo.trip")
            state.current?.start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 4)) ?? .now
            let amber = TravelBag(id: trip.id, name: L.t("demo.bag.amber"))
            let blue = TravelBag(name: L.t("demo.bag.blue"))
            let daypack = TravelBag(name: L.t("demo.bag.daypack"), kind: .carryOn)
            try state.saveBags([amber, blue, daypack], tripID: trip.id)
            for item in trip.items {
                if let kind = item.firstNightKind {
                    let bag: TravelBag
                    if item.memberID == mia.id && kind == .top { bag = amber }
                    else if item.memberID == leo.id && kind == .socks { bag = blue }
                    else { bag = daypack }
                    let size = kind == .top ? (item.memberID == mia.id ? "110" : "130") : ""
                    let contents = [BagQuantity(bagID: bag.id, count: item.quantity)]
                    try state.saveBagContents(contents, itemID: item.id, quantity: item.quantity,
                                              kind: item.nightKind, size: size, locked: false)
                }
                if item.memberID == nil || (item.memberID == mia.id && item.spec.standard == .sandals) {
                    try state.setPacked(item.id, date: .now)
                }
            }
            if let charger = trip.items.first(where: { $0.spec.standard == .charger }), let target = charger.sources.first {
                try state.review(item: charger, targetID: target.templateID, action: .forgot)
            }
            if let sandals = trip.items.first(where: { $0.spec.standard == .sandals }), let target = sandals.sources.first {
                try state.review(item: sandals, targetID: target.templateID, action: .optional)
            }
        } catch { return PackingState() }
        return state
    }
}
