import XCTest
import SwiftUI
@testable import custom_train_timetable

final class custom_train_timetableTests: XCTestCase {
    func testIchigayaExpressAndHolidayRollover() {
        let weekday = BakuroTimetable.schedule(for: .ichigaya, on: date("2026-11-02 12:00:00"))
        XCTAssertEqual(weekday.map(\.time), ["17:44", "18:10", "18:50", "19:34"])
        XCTAssertTrue(weekday.allSatisfy(\.express))
        let holiday = BakuroTimetable.schedule(for: .ichigaya, on: date("2026-11-03 12:00:00"))
        XCTAssertEqual(holiday.map(\.time), ["16:27", "17:07", "17:45", "18:14", "18:42"])
        XCTAssertEqual(holiday.map(\.destination), ["本八幡", "本八幡", "大島", "大島", "大島"])
        let next = BakuroTimetable.nextDepartures(for: .ichigaya, after: date("2026-11-02 19:34:01"))
        XCTAssertEqual(next.first?.date, date("2026-11-03 16:27:00"))
    }
    private func date(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: string)!
    }

    func testVerifiedNormalSchedulesAndExpressDestinations() {
        let monday = date("2026-11-02 12:00:00")
        let sunday = date("2026-11-01 12:00:00")
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakurocho, on: monday).count, 38)
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakurocho, on: sunday).count, 31)
        let weekday = BakuroTimetable.schedule(for: .bakuroyokoyama, on: monday)
        XCTAssertEqual(weekday.filter { !$0.express && $0.destination == "新宿" }.map(\.time), ["16:30", "17:13", "00:13"])
        XCTAssertEqual(weekday.filter(\.express).map(\.time), ["07:27", "09:19", "09:38", "10:05", "17:34"])
        XCTAssertEqual(weekday.first { $0.time == "09:19" }?.destination, "橋本")
        XCTAssertFalse(weekday.contains { !$0.express && $0.destination == "笹塚" })
        let holiday = BakuroTimetable.schedule(for: .bakuroyokoyama, on: sunday)
        XCTAssertFalse(holiday.contains { !$0.express && $0.destination == "笹塚" })
        XCTAssertEqual(holiday.filter { !$0.express && $0.destination == "新宿" }.count, 19)
        XCTAssertEqual(holiday.filter(\.express).map(\.time), ["07:18", "08:24", "09:24", "10:30"])
        XCTAssertEqual(holiday.first { $0.time == "07:18" }?.destination, "京王多摩センター")
    }

    func testNationalSubstituteAndCitizensHolidays() {
        for day in ["2026-11-03", "2026-05-06", "2026-09-22", "2027-03-22"] {
            XCTAssertEqual(BakuroTimetable.dayType(on: date(day + " 12:00:00")), .holiday)
        }
        XCTAssertEqual(BakuroTimetable.dayType(on: date("2026-11-02 12:00:00")), .weekday)
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakuroyokoyama, on: date("2026-11-03 12:00:00")).count, 23)
    }

    func testMidnightKeepsPreviousServiceDayThenChangesToHoliday() {
        let next = BakuroTimetable.nextDepartures(for: .bakuroyokoyama, after: date("2026-11-02 23:59:00"))
        XCTAssertEqual(next[0].date, date("2026-11-03 00:13:00"))
        XCTAssertEqual(next[0].train.day, .weekday)
        XCTAssertEqual(next[1].date, date("2026-11-03 07:10:00"))
        XCTAssertEqual(next[1].train.day, .holiday)
        let afterDeparture = BakuroTimetable.nextDepartures(for: .bakuroyokoyama, after: date("2026-11-03 00:13:01"))
        XCTAssertEqual(afterDeparture[0].date, date("2026-11-03 07:10:00"))
        let jr = BakuroTimetable.nextDepartures(for: .bakurocho, after: date("2026-11-02 23:59:00"))
        XCTAssertEqual(jr.map(\.date), [date("2026-11-03 00:00:00"), date("2026-11-03 00:24:00")])
    }

    func testConstructionDayAppliesOnlyToJRAndRollsOverAtThreeAM() {
        let day = date("2026-11-07 12:00:00")
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakurocho, on: day).count, 115)
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakuroyokoyama, on: day).count, 23)
        let next = BakuroTimetable.nextDepartures(for: .bakurocho, after: date("2026-11-07 00:01:00"))
        XCTAssertEqual(next[0].date, date("2026-11-07 00:24:00"))
        XCTAssertEqual(next[0].train.day, .weekday)
        XCTAssertEqual(next[1].date, date("2026-11-07 05:19:00"))
        XCTAssertEqual(BakuroTimetable.schedule(for: .bakurocho, on: date("2026-11-08 12:00:00")).count, 31)
    }

    func testCountdownRecreatesDatesOnFutureDaysAndDoesNotRepeatDepartedTrains() {
        let next = BakuroTimetable.nextDepartures(for: .bakuroyokoyama, after: date("2026-11-02 07:27:01"))
        XCTAssertEqual(next.map(\.date), [date("2026-11-02 09:19:00"), date("2026-11-02 09:38:00")])
        let later = BakuroTimetable.nextDepartures(for: .bakuroyokoyama, after: date("2026-11-04 17:34:01"))
        XCTAssertEqual(later[0].date, date("2026-11-05 00:13:00"))
        XCTAssertEqual(later[1].date, date("2026-11-05 07:27:00"))
        XCTAssertTrue(BakuroTimetable.nextDepartures(for: .bakurocho, after: .now, count: 0).isEmpty)
    }
    func testAirportExpressSchedulesAndNextDay() {
        let monday = date("2026-11-02 12:00:00")
        let sunday = date("2026-11-08 12:00:00")
        let north = BakuroTimetable.schedule(for: .mitaToHigashinihombashi, on: monday)
        let south = BakuroTimetable.schedule(for: .higashinihombashiToMita, on: sunday)
        XCTAssertEqual(north.count, 14)
        XCTAssertEqual(south.count, 16)
        XCTAssertEqual(north.first?.time, "10:08")
        XCTAssertEqual(north.last?.destination, "宗吾参道")
        XCTAssertEqual(south.first?.time, "06:32")
        XCTAssertTrue(north.allSatisfy { $0.label.contains("エアポート快特") })
        XCTAssertEqual(BakuroTimetable.nextDepartures(for: .higashinihombashiToMita, after: date("2026-11-02 23:00:00")).first?.train.time, "06:32")
    }
    func testToeiStatusSelectionAndExpiry() throws {
        let json = """
        [{"odpt:railway":"odpt.Railway:Toei.Asakusa","dc:date":"2026-11-28T12:00:00+09:00","dct:valid":"2026-11-28T12:05:00+09:00","odpt:trainInformationText":{"ja":"浅草線情報"}},
         {"odpt:railway":"odpt.Railway:Toei.Shinjuku","dc:date":"2026-11-28T12:00:00+09:00","dct:valid":"2026-11-28T12:05:00+09:00","odpt:trainInformationText":{"ja":"遅延しています"}}]
        """.data(using: .utf8)!
        let railway = try XCTUnwrap(BakuroRoute.bakuroyokoyama.toeiRailway)
        let status = try ToeiServiceStatus.parse(json, railway: railway, now: date("2026-11-28 12:01:00"))
        XCTAssertEqual(status.message, "遅延しています")
        XCTAssertTrue(status.isValid(for: railway, at: date("2026-11-28 12:04:59")))
        XCTAssertFalse(status.isValid(for: railway, at: date("2026-11-28 12:05:00")))
        XCTAssertFalse(status.isValid(for: "odpt.Railway:Toei.Asakusa", at: date("2026-11-28 12:01:00")))
        XCTAssertThrowsError(try ToeiServiceStatus.parse(json, railway: railway, now: date("2026-11-28 12:05:00")))
        XCTAssertThrowsError(try ToeiServiceStatus.parse(json, railway: "unknown", now: date("2026-11-28 12:01:00")))
        XCTAssertNil(BakuroRoute.bakurocho.toeiRailway)
        XCTAssertEqual(BakuroRoute.mitaToHigashinihombashi.toeiRailway, "odpt.Railway:Toei.Asakusa")
    }
    func testToeiBadgeClassification() {
        XCTAssertEqual(ToeiStatusPresentation.classify("現在、１５分以上の遅延はありません。"), .normal)
        XCTAssertEqual(ToeiStatusPresentation.classify("現在、平常どおり運転しています。"), .normal)
        XCTAssertEqual(ToeiStatusPresentation.classify("現在、１５分以上の遅延はありません。ただし、一部列車が運休しています。"), .disrupted)
        XCTAssertEqual(ToeiStatusPresentation.classify("一部列車に遅れが出ています。"), .disrupted)
        XCTAssertEqual(ToeiStatusPresentation.classify("全線で運転を見合わせています。"), .suspended)
    }
    private func liveFixture(delay: Int? = 300, now: Date, time: String = "23:36", calendar: String = "Weekday") throws -> JRLiveSnapshot {
        let iso = ISO8601DateFormatter()
        let report = JRTrainReport(id: "odpt.Train:JR-East.SobuRapid.2354F", railway: JRData.railway,
            number: "2354F", direction: JRData.inbound, destinations: [JRData.tokyo], delay: delay,
            issued: iso.string(from: now.addingTimeInterval(-30)), valid: iso.string(from: now.addingTimeInterval(270)),
            fromStation: "odpt.Station:JR-East.SobuRapid.Kinshicho", toStation: JRData.station)
        // Decode the same JSON shape returned by the live StationTimetable endpoint.
        let data = try JSONSerialization.data(withJSONObject: [[
            "odpt:station": JRData.station, "odpt:railway": JRData.railway,
            "odpt:railDirection": JRData.inbound, "odpt:calendar": "odpt.Calendar:" + calendar,
            "odpt:stationTimetableObject": [["odpt:departureTime": time,
                "odpt:train": report.id, "odpt:trainNumber": "2354F", "odpt:destinationStation": [JRData.tokyo]]]
        ]])
        return JRLiveSnapshot(fetchedAt: now, timetables: try JSONDecoder().decode([JRStationTimetable].self, from: data), trains: [report])
    }

    func testDelayedTrainRemainsAfterScheduledTimeAndCountdownUsesExpectedTime() throws {
        let now = date("2026-12-01 23:38:00")
        let live = try liveFixture(now: now)
        let next = live.nextDepartures(for: .bakurocho, after: now)
        XCTAssertEqual(next[0].train.time, "23:36")
        XCTAssertEqual(next[0].date, date("2026-12-01 23:36:00"))
        XCTAssertEqual(next[0].expectedDate, date("2026-12-01 23:41:00"))
        XCTAssertEqual(next[0].delayLabel, "5分遅れ")
        XCTAssertEqual(next[1].train.time, "00:00")
        XCTAssertNil(next[1].delaySeconds)
        XCTAssertEqual(next[1].delayLabel, "遅延未確認")
        XCTAssertEqual(live.nextDepartures(for: .bakurocho, after: date("2026-12-01 23:41:01")).first?.train.time, "00:00")
    }

    func testFreshZeroIsOnTimeButMissingAndExpiredReportsStayUnknown() throws {
        let now = date("2026-12-01 23:34:00")
        let departure = BakuroTimetable.nextDepartures(for: .bakurocho, after: now).first!
        let zero = try liveFixture(delay: 0, now: now)
        XCTAssertEqual(zero.delaySeconds(for: departure, at: now), 0)
        XCTAssertNil(try liveFixture(delay: nil, now: now).delaySeconds(for: departure, at: now))
        XCTAssertNil(zero.delaySeconds(for: departure, at: now.addingTimeInterval(270)))
        var failed = zero
        failed.failure = .unauthorized
        XCTAssertNil(failed.delaySeconds(for: departure, at: now))
        XCTAssertEqual(failed.label(at: now), "認証エラー")
    }

    func testNoDelayIsBorrowedFromAnotherTrainOrServiceDay() throws {
        let now = date("2026-12-01 23:34:00")
        let departure = BakuroTimetable.nextDepartures(for: .bakurocho, after: now).first!
        var live = try liveFixture(now: now)
        let unrelated = JRTrainReport(id: "other", railway: JRData.railway, number: "999F",
            direction: JRData.inbound, destinations: [JRData.tokyo], delay: 1200,
            issued: live.trains[0].issued, valid: live.trains[0].valid, fromStation: JRData.station, toStation: nil)
        live.trains = [unrelated]
        XCTAssertNil(live.delaySeconds(for: departure, at: now))
        live = try liveFixture(now: now)
        let tomorrow = BakuroDeparture(train: departure.train, date: departure.date.addingTimeInterval(86400))
        XCTAssertNil(live.delaySeconds(for: tomorrow, at: now))
        live.timetables = try liveFixture(now: now, calendar: "SaturdayHoliday").timetables
        XCTAssertNil(live.delaySeconds(for: departure, at: now))
    }

    func testMidnightDelayUsesPreviousServiceDay() throws {
        let now = date("2026-12-02 00:01:00")
        let live = try liveFixture(now: now, time: "00:00")
        let first = live.nextDepartures(for: .bakurocho, after: now).first!
        XCTAssertEqual(first.train.minute, 1440)
        XCTAssertEqual(first.expectedDate, date("2026-12-02 00:05:00"))
        XCTAssertEqual(first.train.day, .weekday)
    }

    func testWrongDirectionDestinationAndAlreadyPassedStationDoNotMatch() throws {
        let now = date("2026-12-01 23:34:00")
        let departure = BakuroTimetable.nextDepartures(for: .bakurocho, after: now).first!
        let live = try liveFixture(now: now)
        let original = live.trains[0]
        for (direction, destinations, from) in [
            ("odpt.RailDirection:Outbound", [JRData.tokyo], JRData.station),
            (JRData.inbound, ["odpt.Station:JR-East.Yokosuka.Ofuna"], JRData.station),
            (JRData.inbound, [JRData.tokyo], "odpt.Station:JR-East.SobuRapid.ShinNihombashi")
        ] {
            var changed = live
            changed.trains = [JRTrainReport(id: original.id, railway: original.railway, number: original.number,
                direction: direction, destinations: destinations, delay: 300, issued: original.issued,
                valid: original.valid, fromStation: from, toStation: nil)]
            XCTAssertNil(changed.delaySeconds(for: departure, at: now))
        }
    }

    func testLineOnScheduleDoesNotProveAnIndividualTrainIsOnTime() throws {
        let now = date("2026-12-01 23:34:00")
        var live = try liveFixture(now: now)
        live.information = [JRLineInformation(railway: JRData.railway, text: ["ja": "平常運転"],
            issued: live.trains[0].issued, valid: live.trains[0].valid)]
        live.trains = []
        XCTAssertEqual(live.label(at: now), "路線：平常運転")
        XCTAssertNil(live.nextDepartures(for: .bakurocho, after: now).first?.delaySeconds)
        XCTAssertEqual(live.label(at: now.addingTimeInterval(301)), "更新待ち")
        let nonJR = live.nextDepartures(for: .bakuroyokoyama, after: now)
        XCTAssertTrue(nonJR.allSatisfy { $0.delaySeconds == nil && $0.date == $0.expectedDate })
    }

    func testValidityRequiresBothTimestampAndPublisherDeadline() {
        let now = date("2026-12-02 00:01:00")
        XCTAssertFalse(JRData.isFresh(issued: nil, valid: "2026-12-02T00:05:00+09:00", at: now))
        XCTAssertFalse(JRData.isFresh(issued: "2026-12-01T23:50:00+09:00", valid: "2026-12-02T00:10:00+09:00", at: now))
        XCTAssertFalse(JRData.isFresh(issued: "2026-12-02T00:03:00+09:00", valid: "2026-12-02T00:10:00+09:00", at: now))
        XCTAssertTrue(JRData.isFresh(issued: "2026-12-02T00:00:45.000+09:00", valid: "2026-12-02T00:05:45+09:00", at: now))
    }


    @MainActor func testJapaneseDelayWidgetRendering() throws {
        let now = Date()
        let live = try liveFixture(now: now)
        let day = BakuroTimetable.dayType(on: BakuroTimetable.serviceDay(at: now))
        let scheduled = now.addingTimeInterval(120)
        let components = BakuroTimetable.calendar.dateComponents([.hour, .minute], from: scheduled)
        let train = BakuroTrain(route: .bakurocho, day: day,
            minute: components.hour! * 60 + components.minute!, destination: "東京")
        let example = BakuroDeparture(train: train, date: scheduled, delaySeconds: 300)
        let departures = [example] + BakuroTimetable.nextDepartures(for: .bakurocho, after: scheduled, count: 2)
        let formatter = ISO8601DateFormatter()
        let statusJSON = try JSONSerialization.data(withJSONObject: [[
            "odpt:railway": "odpt.Railway:Toei.Shinjuku",
            "dc:date": formatter.string(from: now),
            "dct:valid": formatter.string(from: now.addingTimeInterval(300)),
            "odpt:trainInformationText": ["ja": "現在、１５分以上の遅延はありません。"]
        ]])
        let toeiStatus = try ToeiServiceStatus.parse(statusJSON, railway: "odpt.Railway:Toei.Shinjuku", now: now)
        let toeiTrain = BakuroTrain(route: .bakuroyokoyama, day: day,
            minute: train.minute, destination: "笹塚", express: true)
        let toeiDepartures = [BakuroDeparture(train: toeiTrain, date: scheduled)]
            + BakuroTimetable.nextDepartures(for: .bakuroyokoyama, after: scheduled, count: 2)
        for (name, width, compact) in [("small", 170.0, true), ("medium", 364.0, false)] {
            for (variant, route, rows, jr) in [
                ("JR-5分遅れ", BakuroRoute.bakurocho, departures, live),
                ("JR-未確認", BakuroRoute.bakurocho, departures.map { BakuroDeparture(train: $0.train, date: $0.date) }, JRLiveSnapshot.pending),
                ("都営", BakuroRoute.bakuroyokoyama, toeiDepartures, JRLiveSnapshot.pending)
            ] {
                let view = BakuroWidgetContent(route: route,
                    departures: rows, serviceStatus: toeiStatus, statusDate: now, compact: compact,
                    liveStatus: jr, referenceDate: now, refreshAction: {})
                    .padding(16).frame(width: width, height: 170)
                    .background { BakuroWidgetBackground() }
                    .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 3
                let rendered = try XCTUnwrap(renderer.uiImage)
                let attachment = XCTAttachment(image: rendered)
                attachment.name = variant + "-統一レイアウト-" + name
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

}
