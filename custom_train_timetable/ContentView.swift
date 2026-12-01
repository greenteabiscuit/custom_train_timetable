//
//  ContentView.swift
//  custom_train_timetable
//
//  Created by lvcha mmm on 2024/01/03.
//

import SwiftUI
import WidgetKit

struct ContentView: View {
    @AppStorage("bakuroRoute") private var routeName = BakuroRoute.bakuroyokoyama.rawValue
    @State private var selection = BakuroDaySelection.automatic
    @State private var live: JRLiveSnapshot = .pending
    @State private var refreshing = false
    @State private var serviceStatus: ToeiServiceStatus?
    @State private var statusLoading = false
    @Environment(\.scenePhase) private var scenePhase
    private var route: BakuroRoute { BakuroRoute(rawValue: routeName) ?? .bakuroyokoyama }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                timetable(at: context.date)
            }
            .navigationTitle("時刻表")
        }
        .onOpenURL { url in
            if let selected = BakuroRoute.allCases.first(where: { $0.path == url.lastPathComponent }) { routeName = selected.rawValue }
        }
        .task { WidgetCenter.shared.reloadAllTimelines() }
        .task(id: "\(routeName)-\(scenePhase == .active)") {
            serviceStatus = nil
            guard route.toeiRailway != nil, scenePhase == .active else { return }
            while !Task.isCancelled {
                await refreshStatus(for: route)
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
        .task(id: "jr-\(routeName)-\(scenePhase == .active)") {
            guard route == .bakurocho, scenePhase == .active else { return }
            while !Task.isCancelled {
                await refreshLiveStatus()
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
            }
        }
        .refreshable { await refreshLiveStatus() }
    }

    @MainActor private func refreshStatus(for requestedRoute: BakuroRoute) async {
        guard let railway = requestedRoute.toeiRailway else { return }
        statusLoading = true
        defer { statusLoading = false }
        do {
            let status = try await ToeiServiceStatus.fetch(railway: railway)
            guard !Task.isCancelled, route == requestedRoute else { return }
            serviceStatus = status
        } catch {
            guard !Task.isCancelled, route == requestedRoute else { return }
            serviceStatus = nil
        }
    }

    @MainActor private func refreshLiveStatus() async {
        guard route == .bakurocho, !refreshing else { return }
        refreshing = true
        live = await JRLiveService.shared.fetch()
        refreshing = false
    }

    private func timetable(at now: Date) -> some View {
        let day = BakuroTimetable.serviceDay(at: now)
        let rows = BakuroTimetable.schedule(for: route, on: day, selection: selection)
        return List {
            Section {
                Picker("駅", selection: $routeName) {
                    ForEach(BakuroRoute.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("station-picker")
                Label("\(route.line) · \(route.summary)", systemImage: "tram.fill")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if route.toeiRailway != nil {
                Section("運行情報") {
                    if let status = serviceStatus, status.railway == route.toeiRailway,
                       status.validUntil > now, status.generatedAt <= now.addingTimeInterval(60) {
                        Text(status.message)
                        Text("情報更新: \(status.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if statusLoading {
                        ProgressView("運行情報を取得中")
                    } else {
                        Text("運行情報を取得できません").foregroundStyle(.secondary)
                    }
                    Button("運行情報を更新") { Task { await refreshStatus(for: route) } }
                    Text("出典: 東京都交通局・公共交通オープンデータ協議会（CC BY 4.0）")
                        .font(.caption2).foregroundStyle(.secondary)
                    Link("データの詳細・ライセンス", destination: URL(string: "https://ckan.odpt.org/dataset/r_train_status-toei")!)
                        .font(.caption)
                }
            }
            Section("ウィジェット") {
                BakuroWidgetContent(route: route,
                    departures: live.nextDepartures(for: route, after: now, count: 3),
                    serviceStatus: serviceStatus, statusDate: now, compact: false,
                    liveStatus: live, referenceDate: now, refreshAction: {
                        Task {
                            if route == .bakurocho { await refreshLiveStatus() }
                            else { await refreshStatus(for: route) }
                        }
                    })
                    .padding(12).frame(height: 160)
                    .background { BakuroWidgetBackground().clipShape(RoundedRectangle(cornerRadius: 20)) }
                    .environment(\.colorScheme, .dark)
                Text("ホーム画面でウィジェットを追加し、長押し →「ウィジェットを編集」→ 駅を選択。市ヶ谷・馬喰町・馬喰横山を選べます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if route == .bakurocho {
                Section("運行情報") {
                    HStack {
                        Text(live.label(at: now))
                        Spacer()
                        Button {
                            Task { await refreshLiveStatus() }
                        } label: {
                            Label("更新", systemImage: "arrow.clockwise")
                        }
                        .disabled(refreshing)
                        .accessibilityIdentifier("refresh-delay")
                    }
                    if let failure = live.failure {
                        Text(failure.explanation).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let updated = live.fetchedAt {
                        Text("取得時刻：\(updated, formatter: BakuroTimetable.timeFormatter)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("発車時刻は遅れを反映した目安です。列車を特定できない場合は「遅延未確認」と表示します。ホーム画面はiOSによって更新間隔が変わるため、更新ボタンで再確認してください。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("出典：公共交通オープンデータセンター（JR東日本・JR東日本アイステイションズ）")
                        .font(.caption2).foregroundStyle(.secondary)
                    Link("JR東日本の公式運行情報", destination: URL(string: "https://traininfo.jreast.co.jp/train_info/line.aspx?gid=1&lineid=sobuline_rapidservice")!)
                }
            }
            Section {
                Picker("ダイヤ", selection: $selection) {
                    ForEach(BakuroDaySelection.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                if selection == .automatic && BakuroTimetable.isConstructionDay(day, route: route) {
                    Text("11月7日は工事のため東京折返し").font(.footnote).foregroundStyle(.orange)
                }
                ForEach(rows) { train in
                    HStack(spacing: 16) {
                        Text(train.serviceTime).font(.title3.monospacedDigit()).frame(width: 82, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(train.label).fontWeight(train.express ? .semibold : .regular)
                            if !train.note.isEmpty { Text(train.note).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .accessibilityIdentifier("train-\(train.minute)-\(train.express ? "express" : "terminating")")
                }
            } header: {
                Text("全時刻表 · \(rows.first?.day.rawValue ?? "") · \(rows.count)本")
            }
            Section {
                Text("時刻表は2026年11月確認。祝日情報は2027年まで。0時台は前日のダイヤです。")
                    .font(.footnote).foregroundStyle(.secondary)
                Link("公式時刻表", destination: BakuroTimetable.sourceURL(for: route,
                    day: rows.first?.day ?? .weekday))
            }
        }
        .tint(route.color)
    }
}

#Preview {
    ContentView()
}
