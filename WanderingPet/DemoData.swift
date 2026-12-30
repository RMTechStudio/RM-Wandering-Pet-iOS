import Foundation

/// 本機 demo 種子：全台北／中／南／東都有寵物等接力，
/// 不管使用者在台灣哪裡，附近都有得玩。正式版由後端種子同名單。
enum DemoData {
    private static func diary(_ entries: [(String, DiaryKind, String, String, TaiwanRegion, Double)]) -> [DiaryEntry] {
        entries.map { item in
            DiaryEntry(
                id: UUID().uuidString,
                nickname: item.0,
                kind: item.1,
                message: item.2,
                photoData: nil,
                photoURL: nil,
                date: Date().addingTimeInterval(-item.5 * 3600),
                placeName: item.3,
                regionRaw: item.4.rawValue
            )
        }
    }

    static func seedPets() -> [Pet] {
        [
            Pet(id: "demo-alang", name: "阿浪", species: .cat, colorVariant: 0, isFeatured: false,
                latitude: 25.0478, longitude: 121.5170, placeName: "台北車站大廳",
                status: .waiting, happiness: 62, hunger: 48, caretakerCount: 12,
                diary: diary([
                    ("小安", .pickup, "在高雄接走阿浪，陪我搭高鐵北上。", "高雄車站", .south, 50),
                    ("小安", .drop, "阿浪到台北了，下一位請接力。", "台北車站大廳", .north, 26)
                ]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-26 * 3600), cooldownUntil: nil),
            Pet(id: "demo-huashan", name: "花花", species: .rabbit, colorVariant: 1, isFeatured: false,
                latitude: 25.0441, longitude: 121.5294, placeName: "華山文創園區",
                status: .waiting, happiness: 80, hunger: 30, caretakerCount: 5,
                diary: diary([("阿哲", .drop, "花花喜歡草地，放在華山等你。", "華山文創園區", .north, 8)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-8 * 3600), cooldownUntil: nil),
            Pet(id: "demo-taoyuan", name: "桃桃", species: .dog, colorVariant: 2, isFeatured: false,
                latitude: 24.9896, longitude: 121.3139, placeName: "桃園車站前站",
                status: .waiting, happiness: 55, hunger: 66, caretakerCount: 3,
                diary: diary([("Mia", .drop, "桃桃有點餓，拜託餵牠。", "桃園車站前站", .north, 15)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-15 * 3600), cooldownUntil: nil),
            Pet(id: "demo-hsinchu", name: "竹竹", species: .fox, colorVariant: 0, isFeatured: false,
                latitude: 24.8016, longitude: 120.9715, placeName: "新竹車站",
                status: .waiting, happiness: 70, hunger: 40, caretakerCount: 4,
                diary: diary([("Kevin", .drop, "竹竹在新竹等下一位旅伴。", "新竹車站", .north, 20)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-20 * 3600), cooldownUntil: nil),
            Pet(id: "demo-taichung", name: "中中", species: .cat, colorVariant: 2, isFeatured: false,
                latitude: 24.1368, longitude: 120.6850, placeName: "台中車站",
                status: .waiting, happiness: 58, hunger: 72, caretakerCount: 7,
                diary: diary([
                    ("阿伯", .pickup, "從台北帶中中回台中。", "台北車站大廳", .north, 72),
                    ("阿伯", .drop, "中中回家鄉了。", "台中車站", .central, 30)
                ]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-30 * 3600), cooldownUntil: nil),
            Pet(id: "demo-tainan", name: "南南", species: .dog, colorVariant: 0, isFeatured: false,
                latitude: 22.9971, longitude: 120.2128, placeName: "台南車站",
                status: .waiting, happiness: 84, hunger: 25, caretakerCount: 6,
                diary: diary([("小魚", .drop, "南南吃飽了，在台南曬太陽等你。", "台南車站", .south, 5)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-5 * 3600), cooldownUntil: nil),
            Pet(id: "demo-kaohsiung", name: "港港", species: .cat, colorVariant: 1, isFeatured: false,
                latitude: 22.6397, longitude: 120.3021, placeName: "高雄車站",
                status: .waiting, happiness: 66, hunger: 52, caretakerCount: 9,
                diary: diary([
                    ("阿浪粉絲", .pickup, "在台中接走港港，一路向南。", "台中車站", .central, 60),
                    ("阿浪粉絲", .drop, "港港抵達高雄，誰帶牠去東部？", "高雄車站", .south, 12)
                ]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-12 * 3600), cooldownUntil: nil),
            Pet(id: "demo-yilan", name: "蘭蘭", species: .rabbit, colorVariant: 2, isFeatured: false,
                latitude: 24.7519, longitude: 121.7583, placeName: "宜蘭車站",
                status: .waiting, happiness: 74, hunger: 38, caretakerCount: 2,
                diary: diary([("小葵", .drop, "蘭蘭在宜蘭，空氣很好。", "宜蘭車站", .east, 10)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-10 * 3600), cooldownUntil: nil),
            Pet(id: "demo-hualien", name: "蓮蓮", species: .fox, colorVariant: 1, isFeatured: false,
                latitude: 23.9935, longitude: 121.6010, placeName: "花蓮車站",
                status: .waiting, happiness: 60, hunger: 58, caretakerCount: 4,
                diary: diary([("山山", .drop, "蓮蓮想去台東，有人順路嗎？", "花蓮車站", .east, 18)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-18 * 3600), cooldownUntil: nil),
            Pet(id: "demo-taitung", name: "東東", species: .dog, colorVariant: 1, isFeatured: false,
                latitude: 22.7936, longitude: 121.1235, placeName: "台東車站",
                status: .waiting, happiness: 78, hunger: 34, caretakerCount: 3,
                diary: diary([("海海", .drop, "東東在台東等看海的人。", "台東車站", .east, 7)]),
                droppedByDeviceID: nil, droppedAt: Date().addingTimeInterval(-7 * 3600), cooldownUntil: nil)
        ]
    }

    /// Chang 一人測試用：在目前位置附近生成一隻測試寵物，完整流程可自己走完。
    static func testPet(latitude: Double, longitude: Double) -> Pet {
        Pet(id: "demo-test-\(UUID().uuidString.prefix(8))", name: "測試小浪", species: .cat,
            colorVariant: 3, isFeatured: false,
            latitude: latitude, longitude: longitude, placeName: "你的附近（測試）",
            status: .waiting, happiness: 65, hunger: 55, caretakerCount: 0,
            diary: [DiaryEntry(id: UUID().uuidString, nickname: "系統", kind: .drop,
                               message: "測試寵物：在你附近生成，讓你一人測完整接力流程。",
                               photoData: nil, photoURL: nil, date: Date(),
                               placeName: "你的附近（測試）",
                               regionRaw: TaiwanRegion.from(latitude: latitude, longitude: longitude).rawValue)],
            droppedByDeviceID: nil, droppedAt: Date(), cooldownUntil: nil)
    }
}
