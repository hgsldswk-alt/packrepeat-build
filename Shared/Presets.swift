import Foundation

enum Preset: String, Codable, CaseIterable, Identifiable {
    case weekend, business, beach, camping, kids, winter, hiking, flight, roadTrip, cruise, festival
    var id: Self { self }

    var title: String {
        switch self {
        case .weekend: L.t("preset.weekend")
        case .business: L.t("preset.business")
        case .beach: L.t("preset.beach")
        case .camping: L.t("preset.camping")
        case .kids: L.t("preset.kids")
        case .winter: L.t("preset.winter")
        case .hiking: L.t("preset.hiking")
        case .flight: L.t("preset.flight")
        case .roadTrip: L.t("preset.road-trip")
        case .cruise: L.t("preset.cruise")
        case .festival: L.t("preset.festival")
        }
    }
    var icon: String {
        switch self {
        case .weekend: "suitcase.rolling"
        case .business: "briefcase"
        case .beach: "sun.horizon"
        case .camping: "tent"
        case .kids: "teddybear"
        case .winter: "snowflake"
        case .hiking: "figure.hiking"
        case .flight: "airplane"
        case .roadTrip: "car"
        case .cruise: "ferry"
        case .festival: "music.note"
        }
    }
    var items: [StandardItem] {
        let basics: [StandardItem] = [.shirts, .socks, .underwear, .toothbrush, .charger, .idCard, .medicine, .pants, .pajamas]
        switch self {
        case .weekend: return basics + [.jacket, .toothpaste, .sandals]
        case .business: return basics + [.laptop, .adapter, .formal, .papers]
        case .beach: return basics + [.sunscreen, .swimsuit, .towel, .dryBag, .sandals]
        case .camping: return basics + [.tent, .sleepingBag, .headlamp, .jacket, .firstAid]
        case .kids: return basics + [.spareClothes, .comfortToy, .wipes, .snacks]
        case .winter: return basics + [.thermals, .gloves, .goggles, .jacket, .adapter, .laundryBag]
        case .hiking: return basics + [.hikingBoots, .rainJacket, .waterBottle, .hat, .sunscreen, .firstAid, .powerBank]
        case .flight: return basics + [.passport, .headphones, .neckPillow, .eyeMask, .powerBank, .adapter]
        case .roadTrip: return basics + [.carCharger, .sunglasses, .waterBottle, .snacks, .trashBags, .cash]
        case .cruise: return basics + [.passport, .formal, .swimsuit, .sunscreen, .motionMeds, .sunglasses, .lanyard]
        case .festival: return basics + [.earplugs, .poncho, .powerBank, .cash, .hat, .sunglasses, .wipes]
        }
    }
    func template() -> Template {
        Template(preset: self, items: items.map { TemplateItem(spec: $0.spec) })
    }
}

enum StandardItem: String, Codable, CaseIterable {
    case shirts, socks, underwear, toothbrush, toothpaste, charger, idCard, medicine, jacket, sandals
    case laptop, adapter, formal, papers, sunscreen, swimsuit, towel, dryBag
    case tent, sleepingBag, headlamp, firstAid, spareClothes, comfortToy, wipes, snacks
    case thermals, gloves, goggles, laundryBag
    case hikingBoots, rainJacket, waterBottle, hat, powerBank, passport, headphones, neckPillow
    case eyeMask, carCharger, sunglasses, trashBags, cash, motionMeds, lanyard, earplugs, poncho
    case umbrella, warmCoat, pants, pajamas

    var title: String {
        switch self {
        case .shirts: L.t("item.shirts")
        case .pants: NightGarment.bottoms.title
        case .pajamas: NightGarment.sleepwear.title
        case .socks: L.t("item.socks")
        case .underwear: L.t("item.underwear")
        case .toothbrush: L.t("item.toothbrush")
        case .toothpaste: L.t("item.toothpaste")
        case .charger: L.t("item.charger")
        case .idCard: L.t("item.id-card")
        case .medicine: L.t("item.medicine")
        case .jacket: L.t("item.jacket")
        case .sandals: L.t("item.sandals")
        case .laptop: L.t("item.laptop")
        case .adapter: L.t("item.adapter")
        case .formal: L.t("item.formal")
        case .papers: L.t("item.papers")
        case .sunscreen: L.t("item.sunscreen")
        case .swimsuit: L.t("item.swimsuit")
        case .towel: L.t("item.towel")
        case .dryBag: L.t("item.dry-bag")
        case .tent: L.t("item.tent")
        case .sleepingBag: L.t("item.sleeping-bag")
        case .headlamp: L.t("item.headlamp")
        case .firstAid: L.t("item.first-aid")
        case .spareClothes: L.t("item.spare-clothes")
        case .comfortToy: L.t("item.comfort-toy")
        case .wipes: L.t("item.wipes")
        case .snacks: L.t("item.snacks")
        case .thermals: L.t("item.thermals")
        case .gloves: L.t("item.gloves")
        case .goggles: L.t("item.goggles")
        case .laundryBag: L.t("item.laundry-bag")
        case .hikingBoots: L.t("item.hiking-boots")
        case .rainJacket: L.t("item.rain-jacket")
        case .waterBottle: L.t("item.water-bottle")
        case .hat: L.t("item.hat")
        case .powerBank: L.t("item.power-bank")
        case .passport: L.t("item.passport")
        case .headphones: L.t("item.headphones")
        case .neckPillow: L.t("item.neck-pillow")
        case .eyeMask: L.t("item.eye-mask")
        case .carCharger: L.t("item.car-charger")
        case .sunglasses: L.t("item.sunglasses")
        case .trashBags: L.t("item.trash-bags")
        case .cash: L.t("item.cash")
        case .motionMeds: L.t("item.motion-meds")
        case .lanyard: L.t("item.lanyard")
        case .earplugs: L.t("item.earplugs")
        case .poncho: L.t("item.poncho")
        case .umbrella: L.t("item.umbrella")
        case .warmCoat: L.t("item.warm-coat")
        }
    }
    var spec: ItemSpec {
        var spec = ItemSpec(name: "", standard: self)
        switch self {
        case .shirts, .socks, .underwear, .pants, .pajamas, .jacket, .sandals, .formal, .swimsuit, .thermals, .gloves,
             .hikingBoots, .rainJacket, .hat, .poncho, .warmCoat: spec.category = .clothes
        case .toothbrush, .toothpaste, .sunscreen, .towel: spec.category = .toiletries
        case .charger, .laptop, .adapter, .powerBank, .headphones, .carCharger: spec.category = .tech
        case .idCard, .papers, .passport, .cash, .lanyard: spec.category = .documents
        case .medicine, .firstAid, .motionMeds, .earplugs: spec.category = .health
        case .spareClothes, .comfortToy, .wipes, .snacks: spec.category = .kids
        case .dryBag, .tent, .sleepingBag, .headlamp, .goggles, .laundryBag,
             .waterBottle, .neckPillow, .eyeMask, .sunglasses, .trashBags, .umbrella: spec.category = .gear
        }
        switch self {
        case .socks, .underwear, .spareClothes: spec.rule = .daily
        case .shirts: spec.rule = .alternate
        default: break
        }
        spec.shared = [.charger, .adapter, .toothpaste, .sunscreen, .tent, .firstAid, .wipes,
                       .powerBank, .carCharger, .trashBags, .motionMeds].contains(self)
        if [.socks, .sandals, .gloves, .hikingBoots, .sunglasses, .earplugs].contains(self) { spec.unit = .pair }
        return spec
    }
}
