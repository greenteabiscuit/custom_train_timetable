import Foundation
import AppIntents
import WidgetKit

/// The challenge API is separate from the regular ODPT Center API.
enum JRData {
    static let railway = "odpt.Railway:JR-East.SobuRapid"
    static let station = "odpt.Station:JR-East.SobuRapid.Bakurocho"
    static let tokyo = "odpt.Station:JR-East.SobuRapid.Tokyo"
    static let inbound = "odpt.RailDirection:Inbound"

    static func date(_ value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: value)
    }

    static func isFresh(issued: String?, valid: String?, at now: Date) -> Bool {
        guard let issued = date(issued), let valid = date(valid) else { return false }
        // Check the publisher's validity as well as an independent five-minute limit.
        return issued <= now.addingTimeInterval(30) && now.timeIntervalSince(issued) <= 300 && now < valid
    }
}

struct JRTrainReport: Decodable {
    let id: String
    let railway: String
    let number: String?
    let direction: String?
    let destinations: [String]?
    let delay: Int?
    let issued: String?
    let valid: String?
    let fromStation: String?
    let toStation: String?

    enum CodingKeys: String, CodingKey {
        case id = "owl:sameAs", railway = "odpt:railway", number = "odpt:trainNumber"
        case direction = "odpt:railDirection", destinations = "odpt:destinationStation"
        case delay = "odpt:delay", issued = "dc:date", valid = "dct:valid"
        case fromStation = "odpt:fromStation", toStation = "odpt:toStation"
    }
}

struct JRStationTimetable: Decodable {
    let station: String?
    let railway: String
    let direction: String?
    let calendar: String?
    let rows: [Row]

    struct Row: Decodable {
        let time: String?
        let train: String?
        let number: String?
        let destinations: [String]?
        enum CodingKeys: String, CodingKey {
            case time = "odpt:departureTime", train = "odpt:train", number = "odpt:trainNumber"
            case destinations = "odpt:destinationStation"
        }
    }
    enum CodingKeys: String, CodingKey {
        case station = "odpt:station", railway = "odpt:railway", direction = "odpt:railDirection"
        case calendar = "odpt:calendar", rows = "odpt:stationTimetableObject"
    }
}

struct JRLineInformation: Decodable {
    let railway: String
    let text: [String: String]?
    let issued: String?
    let valid: String?
    enum CodingKeys: String, CodingKey {
        case railway = "odpt:railway", text = "odpt:trainInformationText"
        case issued = "dc:date", valid = "dct:valid"
    }
}

enum JRLiveFailure: Error {
    case missingKey, unauthorized, unavailable
    var label: String {
        switch self {
        case .missingKey: return "未設定"
        case .unauthorized: return "認証エラー"
        case .unavailable: return "取得できません"
        }
    }
    var explanation: String {
        switch self {
        case .missingKey: return "遅延情報用のキーが設定されていません。"
        case .unauthorized: return "チャレンジ2026用アクセストークンを確認してください。"
        case .unavailable: return "遅延情報を取得できませんでした。時刻表の予定時刻を表示しています。"
        }
    }
}

struct JRLiveSnapshot {
    var fetchedAt: Date?
    var timetables: [JRStationTimetable] = []
    var trains: [JRTrainReport] = []
    var information: [JRLineInformation] = []
    var failure: JRLiveFailure?

    static let pending = JRLiveSnapshot()

    func lineText(at now: Date) -> String? {
        guard failure == nil else { return nil }
        return information.first {
            $0.railway == JRData.railway && JRData.isFresh(issued: $0.issued, valid: $0.valid, at: now)
        }?.text?["ja"]
    }

    func label(at now: Date) -> String {
        if let failure { return failure.label }
        if let text = lineText(at: now) { return "路線：\(text)" }
        if trains.contains(where: { $0.railway == JRData.railway && JRData.isFresh(issued: $0.issued, valid: $0.valid, at: now) }) {
            return "列車情報取得済み"
        }
        return fetchedAt == nil ? "確認中" : "更新待ち"
    }

    /// Match the scheduled departure to its exact train; never apply a line-wide maximum delay.
    func delaySeconds(for departure: BakuroDeparture, at now: Date) -> Int? {
        guard failure == nil, departure.train.route == .bakurocho,
              BakuroTimetable.dateKey(BakuroTimetable.serviceDay(at: departure.date)) ==
                BakuroTimetable.dateKey(BakuroTimetable.serviceDay(at: now)),
              !BakuroTimetable.isConstructionDay(BakuroTimetable.serviceDay(at: departure.date), route: .bakurocho)
        else { return nil }
        let calendarID = departure.train.day == .weekday ? "odpt.Calendar:Weekday" : "odpt.Calendar:SaturdayHoliday"
        let rows = timetables.filter {
            $0.railway == JRData.railway && $0.station == JRData.station &&
            $0.direction == JRData.inbound && $0.calendar == calendarID
        }.flatMap(\.rows).filter {
            $0.time == departure.train.time && $0.destinations == [JRData.tokyo]
        }
        guard rows.count == 1, let row = rows.first else { return nil }
        let matches = trains.filter { train in
            train.railway == JRData.railway && train.direction == JRData.inbound &&
            train.destinations == [JRData.tokyo] &&
            ((row.train != nil && train.id == row.train) || (row.number != nil && train.number == row.number)) &&
            JRData.isFresh(issued: train.issued, valid: train.valid, at: now)
        }
        guard matches.count == 1, let report = matches.first,
              let delay = report.delay, delay >= 0,
              // An inbound train already beyond Bakurocho cannot still be boarded there.
              !["odpt.Station:JR-East.SobuRapid.ShinNihombashi", JRData.tokyo].contains(report.fromStation ?? "")
        else { return nil }
        return delay
    }

    func nextDepartures(for route: BakuroRoute, after now: Date, count: Int = 3) -> [BakuroDeparture] {
        guard route == .bakurocho else { return BakuroTimetable.nextDepartures(for: route, after: now, count: count) }
        // Include scheduled times that have passed: a delayed train may still be approaching.
        let candidates = BakuroTimetable.nextDepartures(for: route, after: now.addingTimeInterval(-6 * 3600), count: 500)
        return candidates.map { departure -> BakuroDeparture in
            var departure = departure
            departure.delaySeconds = delaySeconds(for: departure, at: now)
            return departure
        }.filter { $0.expectedDate >= now }
            .sorted { $0.expectedDate < $1.expectedDate }
            .prefix(max(0, count)).map { $0 }
    }
}

actor JRLiveService {
    static let shared = JRLiveService()
    private var cachedTimetables: [JRStationTimetable]?
    private var timetableDay: String?

    private var key: String? {
        guard let url = Bundle.main.url(forResource: "ODPTConfiguration", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let config = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
              let key = config["ChallengeAccessToken"], !key.isEmpty else { return nil }
        return key
    }

    private func request<T: Decodable>(_ type: T.Type, resource: String, parameters: [String: String], key: String) async throws -> T {
        var url = URLComponents(string: "https://api-challenge.odpt.org/api/v4/\(resource)")!
        url.queryItems = (parameters.merging(["acl:consumerKey": key]) { _, new in new })
            .sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: url.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw JRLiveFailure.unavailable }
        if response.statusCode == 401 || response.statusCode == 403 { throw JRLiveFailure.unauthorized }
        guard response.statusCode == 200 else { throw JRLiveFailure.unavailable }
        return try JSONDecoder().decode(type, from: data)
    }

    private func timetables(key: String, now: Date) async throws -> [JRStationTimetable] {
        let day = BakuroTimetable.dateKey(BakuroTimetable.serviceDay(at: now))
        if day == timetableDay, let cachedTimetables { return cachedTimetables }
        let result = try await request([JRStationTimetable].self, resource: "odpt:StationTimetable",
                                      parameters: ["odpt:station": JRData.station], key: key)
        cachedTimetables = result
        timetableDay = day
        return result
    }

    func fetch(now: Date = .now) async -> JRLiveSnapshot {
        guard let key else { return JRLiveSnapshot(failure: .missingKey) }
        do {
            async let trains = request([JRTrainReport].self, resource: "odpt:Train",
                                       parameters: ["odpt:railway": JRData.railway], key: key)
            async let schedule = timetables(key: key, now: now)
            async let information = try? request([JRLineInformation].self, resource: "odpt:TrainInformation",
                                                 parameters: ["odpt:railway": JRData.railway], key: key)
            let result = try await (schedule, trains, information)
            return JRLiveSnapshot(fetchedAt: .now, timetables: result.0, trains: result.1, information: result.2 ?? [])
        } catch let failure as JRLiveFailure {
            return JRLiveSnapshot(failure: failure)
        } catch {
            // URLSession errors can contain the URL and token; never log or display them.
            return JRLiveSnapshot(failure: .unavailable)
        }
    }
}

struct RefreshServiceStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "運行情報を更新"
    static var description = IntentDescription("表示中の路線の運行情報を再取得します。")
    func perform() async throws -> some IntentResult {
        WidgetCenter.shared.reloadTimelines(ofKind: "custom_train_timetable_widget")
        return .result()
    }
}
