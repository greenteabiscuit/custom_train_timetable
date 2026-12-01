# custom_train_timetable

Personal iOS timetable and configurable Home Screen widget.

Long-press the widget, choose **Edit Widget**, and select a station. Existing 東十条,
王子神谷, and 代々木上原 configurations are preserved. Added on 2026-11-02:

- **馬喰町**: Tokyo-terminating Sobu Rapid trains, 38 weekday / 31 weekend-holiday departures.
- **馬喰横山**: Shinjuku-terminating trains and all westbound Toei express trains,
  8 weekday / 23 weekend-holiday departures. Destinations and express labels appear in the widget.
- Line-color accents: Sobu Rapid blue (`#007AC0`) and Toei Shinjuku green (`#B0BF1E`).

Schedules are bundled offline, checked 2026-11-02. The new stations use Tokyo time,
Japanese holidays through 2027, and the previous service day for departures before 03:00.
The JR Tokyo-turnback construction timetable (115 departures) applies only to the
2026-11-07 service day. Refresh the bundled timetable after future timetable revisions.

Sources: [JR East](https://timetables.jreast.co.jp/timetable/list1220.html),
[Toei weekday](https://www.kotsu.metro.tokyo.jp/subway/timetable/shinjuku/S09WD.html),
[Toei weekend/holiday](https://www.kotsu.metro.tokyo.jp/subway/timetable/shinjuku/S09WH.html),
[Cabinet Office holidays](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html).

Validation: five scheduling unit tests and the new-station UI test passed on iOS 26.2.
The widget entity query was also run to verify both new stations are suggested and
resolve by ID while retaining the legacy station choices and default.

Added on 2026-11-06: **三田 → 東日本橋** and **東日本橋 → 三田**,
filtered to Asakusa Line エアポート快特 services in the app and widget.
Weekday and weekend/holiday schedules are bundled from the Toei timetables:
[三田 weekdays](https://www.kotsu.metro.tokyo.jp/subway/timetable/asakusa/A08ND.html),
[三田 weekends](https://www.kotsu.metro.tokyo.jp/subway/timetable/asakusa/A08NH.html),
[東日本橋 weekdays](https://www.kotsu.metro.tokyo.jp/subway/timetable/asakusa/A15SD.html),
and [東日本橋 weekends](https://www.kotsu.metro.tokyo.jp/subway/timetable/asakusa/A15SH.html).

The 馬喰横山 timetable includes 新宿-terminating trains and westbound express trains, including expresses bound for 笹塚.

The app displays Toei line-wide service status for Shinjuku and Asakusa routes.
It refreshes while open and shows unavailable if the response is missing, expired, or inaccessible.
Source: [Toei / Public Transportation Open Data Center](https://ckan.odpt.org/dataset/r_train_status-toei), CC BY 4.0.
The widget also displays Toei line status and its update time. WidgetKit controls refresh timing; expired information is marked unavailable. Departure times remain scheduled times.

Added on 2026-12-02: Japanese live delay information for **馬喰町 → 東京止まり**.
The app and small/medium widgets display **5分遅れ**, **定刻**, or **遅延未確認**.
A matched delay updates the estimated departure and countdown, and a delayed train
remains visible after its original scheduled departure until its estimate passes.
The original scheduled time remains visible when delayed. Other routes keep their
offline schedules.

The implementation matches a departure by service day/calendar, station, direction,
Tokyo destination, scheduled minute, and train ID/number from ODPT StationTimetable
and Train. The line-level status is separately labelled **路線：平常運転**; it never
implies that a specific train has zero delay. Missing, expired, ambiguous, or failed
reports remain unconfirmed. Freshness checks use `dc:date`, `dct:valid`, and a maximum
age of five minutes. Past Shin-Nihombashi/Tokyo locations cannot supply boardable
Bakurocho estimates.

Data comes from the [JR East train location dataset](https://ckan.odpt.org/en/dataset/jreast__r_train_location)
and [JR East i-Stations operation information](https://ckan.odpt.org/en/dataset/jr-train-status-information-by-jr-east-i-stations),
under the Challenge 2026 limited license and specific terms. Check those terms
before distributing an app. JSON endpoints use `https://api-challenge.odpt.org/api/v4/`;
the ordinary ODPT Center token does not authorize these JR feeds.

Personal build setup (run again after changing the token, then rebuild):

```sh
python3 scripts/configure-odpt.py /path/to/odpt_access_key.txt
```

This generates `.local/ODPTConfiguration.plist`, ignored by Git and copied into
both the app and widget bundles. The token is never printed or included in tracked
source. This is for a personal installed build; do not distribute a bundle containing
your personal token. Generate this local file before building a fresh checkout.

The app fetches every 60 seconds while its JR screen is active, with pull-to-refresh
and an update button. The widget requests an automatic refresh after 5 minutes,
but iOS controls delivery; its update button requests a new timeline. Timeline entries
expire reports at the source's validity deadline, and show **更新待ち** / **遅延未確認**
when stale. This is periodically refreshed information, not a continuously streaming
Home Screen display. The fetched time is shown beside the status.


The JR and Toei widgets share one layout: station heading, expected/scheduled
departure, service/day badges, countdown, and a bottom status badge with timestamp
and refresh button. JR train-specific delay appears beside the service/day badges;
when delayed, the original scheduled time appears next to the countdown.
