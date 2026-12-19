# Changelog

## 1.18.0

Targets Spider API contract `1.18`.

### Added

- **`TripDetails.continuesAs`** and **`TripDetails.continuesFrom`** (`TripContinuation?`) on routing `trip`: the
  trip the same vehicle runs right after or right before the answered one, on which a rider stays on board (the
  trip a plan's leg with `interlineWithPreviousLeg` carries on with). A `TripContinuation` carries the trip's
  `gtfsId` and `serviceDate` (the values to call `trip` with), its route fields (`routeGtfsId`, `routeShortName`,
  `routeLongName`, `routeColor`, `routeTextColor`, `mode`), its `headsign`, and `handOffGeometry`: the path the
  vehicle drives between the two trips, part of neither trip's `geometry`, empty when the lines meet at one place
  or the path is not known. Null for the last (or first) trip of a block, when the trips don't meet, for a
  frequency-based or canceled trip, and on a date the trip does not run.

### Changed

- Documented that `TripDetails.geometry` never includes the path to or from another trip, and that on a leg with
  `interlineWithPreviousLeg`, `Leg.geometry` starts where the previous leg ended with the hand-off path first and
  `Leg.distanceMeters` includes it.

## 1.17.0

Targets Spider API contract `1.17`.

### Added

- **`StopTimeUpdate.levelDelays`** (`StopLevelDelays?`) on realtime `tripUpdates` and `delays`: the stop's arrival
  and departure at each reliability level (`standard`, `safe`, `verySafe`, each a `StopLevelDelay` of
  `arrivalDelay` / `departureDelay` in seconds from the schedule, positive when late; null on a side without a level
  prediction). They keep a routing response's level times current (`levelArrivalEpochMs`, `levelDepartureEpochMs`,
  `Leg.startLevel` / `Leg.endLevel`). Present on the stops ahead of a run Spider predicts from its vehicle's
  positions, null on the others.

## 1.16.0

Targets Spider API contract `1.16`.

### Added

- **`Leg.typicalStartArrivalDelay`** (`Duration?`): how late the trip arrives at the leg's boarding stop at the
  requested `reliability`, never below zero; the same history as `typicalArrivalDelay`, taken at the boarding stop.
  It moves none of the leg's times. History only, so null without `reliability`, for a trip with live realtime and
  on a walk leg.

## 1.15.0

Targets Spider API contract `1.15`. Breaking, released as a minor under contract waiver
`reliability-arrival-departure`.

### Added

- **`typicalDepartureDelay`** (`Duration?`) on `Leg`, `Departure` and `TripStop`: how early the trip departs at the
  requested `reliability`, never above zero. History only, so null for a trip with live realtime, as
  `typicalArrivalDelay`.
- **`levelArrivalEpochMs`** and **`levelDepartureEpochMs`** (`int?`) on `Departure` and `TripStop`: the trip's
  arrival and departure at the requested `reliability`; for a live trip, predicted from what the vehicle has passed.
  Null without `reliability`, on a canceled trip, and for a live trip at a passed stop or without a prediction.
- **`Leg.startLevel`** / **`Leg.endLevel`** (`String?`, ISO-8601) and **`Leg.startLevelDelay`** /
  **`Leg.endLevelDelay`** (`Duration?`): the boarding time to be at the stop by and the arrival at the requested
  `reliability`, and their difference from the schedule.
- **`LevelDelays`**: one level of `estimatedDelays`, with `arrivalDelay` (`Duration`, never below zero) and
  `departureDelay` (`Duration?`, never above zero; null when the history has no early side at the stop).

### Changed (breaking)

- `Departure.typicalDelay` and `TripStop.typicalDelay` are renamed **`typicalArrivalDelay`**.
- `EstimatedDelays.standard`, `safe` and `verySafe` are `LevelDelays`, not `Duration`.
- With `reliability`, planning boards only trips whose level departure the rider makes and arrives at the level
  arrival; a live trip's level times are predicted from what its vehicle has passed.

## 1.14.0

Targets Spider API contract `1.14`.

### Added

- **`TripProgress.type`** (`TripProgressType`): `measured` is Spider's latest measurement of the vehicle's position,
  `estimated` places the vehicle on the run's forecast times, so it keeps moving between positions, and between none
  for a run Spider hasn't measured. An estimate starts from the last measurement, never goes back behind it and never
  passes the trip's last stop. A type this SDK doesn't know maps to `TripProgressType.unknown`.
- **`TripProgress.lastMeasured`** (`TripMeasurement?`): Spider's latest measurement on the run, however old, with
  `stopSequence` and `timestampEpochMs`; the same stop and time as the progress when `measured`. Null when Spider
  has never measured the run.
- `TripProgress.timestampEpochMs` is the time the progress is for: the measured position's, or the estimate's.
  `fraction`, when estimated, is the elapsed share of the hop's forecast time.

### Changed (breaking)

- The `TripProgress` constructor takes a required `type`.

## 1.13.0

Targets Spider API contract `1.13`.

### Added

- **`TripUpdate.progress`** (`TripProgress?`): where the run's vehicle is along the trip, as Spider measures it from
  the vehicle's positions on the trip's path, for drawing the vehicle on the trip. **`TripProgress`** carries
  `stopSequence` (the stop the vehicle is at or last left, the routing trip's `stopPosition`), `departed` (false at
  that stop, true once it has left it), `fraction` (0 to 1 of the way to the next stop, 0 while not departed, null
  when the path doesn't place both stops) and `timestampEpochMs` (the vehicle position it is measured from). The
  stops it has left carry the times measured there, or `NO_DATA`, never a prediction. Null while Spider doesn't
  track the run.

## 1.12.0

Targets Spider API contract `1.12`.

### Added

- **`RoutePreferences`** and **`PlanOptions.preferences`**: the contract's routing preferences the SDK didn't
  expose. `walkSpeed`, `walkReluctance` and `boardCost` are sent under `preferences.street.walk`, `transferCost`
  and `transferSlack` under `preferences.transit.transfer` (beside `maximumTransfers` from `maxTransfers`),
  `waitReluctance` and `boardSlack` under `preferences.transit.board`, `alightSlack` under
  `preferences.transit.alight`, and `excludedRoutes` / `excludedAgencies` (feed-prefixed ids) as one
  `preferences.transit.filters` exclusion. Slacks are `Duration`s, sent as ISO-8601. Used by `plan`, `planStream`,
  `planStreamNext` and `planStreamPrevious`, and kept on the `Route` so `planNext` / `planPrevious` resend them.
- Each member left out keeps the environment's default, and empty exclusions exclude nothing, so
  `RoutePreferences()` sends the same body as no preferences. A value outside the contract's fixed range (a walking
  speed under 0.1, a multiplier outside 0.1 to 100000, a cost outside 0 to 1000000, a slack outside zero to 1 hour)
  fails with `badRequest` for its contract path (`preferences.transit.board.slack is out of range`) without a
  request.
- **`PlanOptions.transitOnly`** (default false): leaves out every itinerary without a transit leg, such as walking
  the whole way. Sent as `modes.transitOnly` only when true, beside `allowedTransitModes` or
  `excludedTransitModes`, on every plan call; `planNext` / `planPrevious` resend it. The contract's `directOnly`
  stays unexposed.
- **`PlanOptions.numberOfItineraries`**: the most itineraries a `plan` page holds, from 1 up to the environment's
  itinerary limit, rejected and never clamped by the API; null means the limit. Sent as `first` on the first page
  and after a cursor, as `last` before one. **`planNext(route, numberOfItineraries:)`** and **`planPrevious(…)`**
  size that page instead; null keeps the size `route` was asked with, and later pages keep the new one.
  `planStream` sizes itself by `targetResults` and ignores it, as it does `searchWindowMinutes`.
- **`RoutePreferences.modeReluctance`** (`Map<TransitMode, double>?`): a multiplier on the time spent riding
  each listed mode, from 0.1 to 100000, that restricts no mode. Without `allowedTransitModes` it is sent as
  contract 1.12's `modes.transit.costs`, in `TransitMode` declaration order and beside `exclude` when modes are
  excluded (an excluded mode stays excluded). With `allowedTransitModes`, each allowed mode's reluctance goes on
  its own `modes.transit.transit[].cost.reluctance`, a mode not allowed loses its reluctance, and `costs` is never
  sent. Non-transit modes are ignored, and null or empty sends nothing. Resent by `planNext` / `planPrevious` and
  every stream continuation. A reluctance outside the range, or not finite, fails with `badRequest`
  (`modes.transit.costs.reluctance is out of range`, or `modes.transit.transit.cost.reluctance` with an
  allow-list) without a request.
- **`ParentStation`** (`gtfsId`, `name`): the station a stop belongs to, whose id plans and departures accept
  for the whole station. **`Leg.fromParentStation`** / **`Leg.toParentStation`** (batch plan and plan stream)
  and **`TripStop.parentStation`** carry it; null for a stop without a station and on a leg end at no stop.
- **`routing.stopDepartures(…)`**: the same parameters and failures as `departures`, an unknown id included,
  returning a **`StopDepartures`** with the stop's `gtfsId`, `name`, `wheelchairBoarding`, `parentStation` and
  the `departures`. A station's departures have a null `parentStation` and `wheelchairBoarding`.
  `departures(…)` keeps its signature and result.

## 1.11.0

Targets Spider API contract `1.11`.

### Added

- **`TripVehicle`**: the vehicle running a trip run, one type wherever the SDK reads a run: `id` (feed-prefixed,
  the same string as `LiveVehicle.vehicleId`), `label`, `wheelchairAccessible` (`WheelchairBoarding`),
  `airConditioning`, `wifi` and `cardPayment`. Each is null when the feed doesn't report it; an unknown
  wheelchair access is null, as on `LiveVehicle`.
- **`TripUpdate.vehicle`**, **`Leg.vehicle`** (batch plan and plan stream), **`Departure.vehicle`** and
  **`TripDetails.vehicle`**: the run's `TripVehicle`, so a departure board or an itinerary can show the vehicle's
  features without a realtime call. Null on a walk leg and until a vehicle is matched to the run. Its
  `wheelchairAccessible` is the vehicle's realtime access, apart from the timetable's
  `Departure.wheelchairAccessible` / `TripDetails.wheelchairAccessible`.

## 1.10.0 - 2026-11-24

Targets Spider API contract `1.10`.

### Added

- **`realtime.tripUpdates(serviceDate, tripIds)`** and **`pollTripUpdates`**: the successor of `delays`, on
  `GET /realtime/v1/trip-updates`. One `TripUpdate` per trip run, so a frequency-based trip may have several, each
  with its `startTime`; `TripUpdates.updatesFor(tripId)` lists a trip's runs. Same limits and validation as
  `delays`.
- **`TripUpdate.modifications`** (experimental, as GTFS-RT `TripModifications`): the detours that apply to the
  run, each a `TripModification` with the replaced span (`startStop` / `endStop`, `StopSelector`s), the
  `replacementStops` (`ReplacementStop`, with `name` and position for a stop the feed defines in realtime),
  `propagatedModificationDelaySeconds`, `alertId`, `lastModifiedEpochMs`, `startTimes` and the detour `shape`.
  A run only modifications select has empty `stopTimeUpdates`. Its shape may change in a later contract version.
- **`LiveVehicle.startTime`**: the run of the trip the vehicle is on (GTFS `HH:MM:SS`), which tells apart the
  runs of a frequency-based trip.
- **`LiveVehicle.wheelchairAccessible`** (`WheelchairBoarding`; null when the feed gives no value or `UNKNOWN`)
  and **`airConditioning`**, **`wifi`**, **`cardPayment`** (null when unknown): what the vehicle reported for the
  trip offers.
- **`vehicleForTrip(…, startTime:)`**, **`trip(…, startTime:)`** and **`estimatedDelays(…, startTime:)`**: pick
  the run of a frequency-based trip by its start time, the same value as `LiveVehicle.startTime` and
  `TripUpdate.startTime`. Null or empty sends nothing and answers the earliest (first) run, as before.

- **`departures(…, excludedModes:)`**: the board leaves out every departure of those modes. The API drops them
  before it counts `numberOfDepartures`, so the board, and each later one paged by `startTime`, still holds up to
  `numberOfDepartures` departures of the other modes. Sent as `excludeModes`.
- **`PlanOptions.excludedTransitModes`**: the modes no itinerary may ride, every other mode staying usable,
  including one the API adds later. Used by `plan`, `planStream`, `planStreamNext` and `planStreamPrevious`, and
  kept on the `Route` so `planNext` / `planPrevious` resend it. Sent as `modes.transit.exclude`.
  `allowedTransitModes` stays; passing both, each non-empty, fails with `badRequest` for `modes.transit`
  (`modes.transit is invalid`) without a request, as the API answers it.
- In both, empty means no filter, and `TransitMode.walk` and `TransitMode.unknown` are ignored, as in
  `allowedTransitModes`.

### Deprecated

- **`realtime.delays`** and **`pollDelays`**: use `tripUpdates` / `pollTripUpdates`. They keep working; the API
  retires `GET /realtime/v1/delays` with notice, no earlier than 2027-05-24. For a frequency-based trip they
  answer the run with the earliest start time.

## 1.9.0

Targets Spider API contract `1.9`.

### Added

- **`PickupDropoffType`**: whether and how a rider boards or alights at a stop, from the feed's GTFS
  `pickup_type` / `drop_off_type`: `scheduled`, `none`, `callAgency` (only after phoning the agency) and
  `coordinateWithDriver` (a stop on request: the rider signals the driver to stop); a type this SDK doesn't know
  is `unknown`. An app can show a stop on request as such in a plan, on a departure board and on a trip's stops.
- **`Leg.pickupType` and `Leg.dropoffType`**: how the rider boards at the leg's start and alights at its end;
  `scheduled` on a walk leg and where the rider stays on board across an interlined pair.
- **`Departure.pickupType` and `Departure.dropoffType`**: how a rider boards and alights at the departure's
  stop. Never `none` for boarding: the board leaves out departures nobody can board.
- **`TripStop.pickupType` and `TripStop.dropoffType`**: how a rider boards and alights at each stop of the trip;
  null when the stop is canceled (the trip is canceled or realtime skips the stop).

## 1.8.0

Targets Spider API contract `1.8`.

### Added

- **`PlaceHit.stop`**: a stop hit's stop as a `Stop`, with the same members and values stop search returns
  (`gtfsId`, `name`, `code`, `wheelchairBoarding`, `modes`, `lat`/`lon` and the admin labels); null for any other
  type.

### Removed (breaking)

- **`Stop.locationType`**: contract 1.8 dropped it from stop search before launch.

## 1.7.1

Targets Spider API contract `1.7`.

### Removed (breaking)

- **`PlaceType.street`**: place search no longer returns streets, so a `street` hit now decodes as
  `PlaceType.unknown`. A query without a house number lists stops, municipalities and points of interest, and no
  addresses; a query with one lists individual addresses.

## 1.7.0

Targets Spider API contract `1.7`.

### Added

- **`client.places.search(query, {near, limit = 10})`**: one search across stops, addresses, streets,
  municipalities and points of interest, best match first, as `PlaceHit`s (`id`, `type`, `name`, `lat`, `lon`,
  `category`, the same `country`/`region`/`district`/`city`/`suburb` labels a `Stop` carries, and `distance`).
  A query with a house number lists individual addresses. With `near` (a `GeoPoint`), the nearer of equally good
  matches ranks first and each hit carries `distance` in metres. A stop hit's `id` is the stop id routing takes.
  `limit` outside 1–20 fails with `SpiderErrorCode.badRequest` (field `limit`) without a request. Calls
  `GET /places/v1/search`.
- **`PlaceType`**: `stop`, `address`, `street`, `place` (a municipality), `poi`; a type this SDK doesn't know is
  `PlaceType.unknown`.
- **`SpiderClientOptions.places`**: the places surface's retry options, like `stops`.

## 1.6.0

Targets Spider API contract `1.6`.

### Added

- **`routing.estimatedDelays(tripId, serviceDate, stopPosition)`**: a trip run's recorded delay at one stop
  (`TripStop.stopPosition`) at each level, as `EstimatedDelays(standard, safe, verySafe)` durations; null when the
  trip, the stop position or its history is unknown. History only, so it is present for a live trip whose
  `typicalDelay` is null. Calls `GET /routing/v1/estimated-delays`.
- **`reliability` on `departures` and `trip`**: the level `typicalDelay` is given at.
- **`LiveVehicle.serviceDate`**: the service date of the trip run the vehicle is on.

### Changed (breaking)

- **`typicalDelay` is null unless `reliability` is passed** (`Departure`, `TripStop`); it was the median.
- **`trip(tripId, serviceDate)` requires the service date**, positional; there is no "today" default. Take it from
  `Leg.serviceDate` or `Departure.serviceDate`. `TripDetails.serviceDate` is non-null and is the requested date.
- **`realtime.vehicles(serviceDate, tripIds)` and `vehicleForTrip(tripId, serviceDate)` require the service date**,
  sent as `serviceDate`; so do `pollVehicles(serviceDate, tripIds)` and `pollVehicleForTrip(tripId, serviceDate)`.
  A malformed date fails with `SpiderErrorCode.badRequest` without a request.

## 1.5.0

Targets Spider API contract `1.5`.

### Added

- **`RoutingErrorCode.noDirectModeConnection`, `noTransitConnectionInSearchWindow` and `outsideBounds`**, the
  contract's full set of eight codes. `outsideBounds` (on `InputField.from` or `to`) is a coordinate outside the
  area the router covers; `noTransitConnectionInSearchWindow` (on `InputField.dateTime`) a transit search that
  found no itinerary leaving inside the window; `noDirectModeConnection` a direct-only plan that found no walk.
  Earlier SDK versions decode them as `RoutingErrorCode.unknown`.

### Changed

- **Visit and pass-through via locations may be mixed** in one plan, in the order given; before contract 1.5 the
  router refused the mix with `via is invalid`.
- **`RoutingErrorCode.locationNotFound` also covers a coordinate** with no street near enough to link to, and
  `walkingBetterThanTransit` a search whose transit itineraries were all worse than walking. A search that kept
  no transit itinerary in the window now says why in `Route.routingErrors` and `PlanStreamDone.routingErrors`.
- **Docs follow contract 1.5**: the router rounds a coordinate to 7 decimals; `PlanOptions.wheelchairAccessible`
  rides only accessible trips and boards and alights only at accessible stops; a pass-through is passed on
  board, by alighting or by starting there; `Leg.realtimeState` is `RealtimeState.scheduled` on a walk leg.

## 1.4.0

Targets Spider API contract `1.4`.

### Added

- **`TripStop.stopPosition`, `Departure.stopPosition`, `Leg.fromStopPosition` and `Leg.toStopPosition`**: a stop's
  position in its trip. A departure, or a leg's boarding and alighting stop, finds its `TripStop` by an equal
  `stopPosition`, also on a trip that visits one stop twice.
- **`TripStop.geometryIndex`**: the index into `TripDetails.geometry` of where the stop sits on the trip's line;
  null when the trip has no geometry or the stop has no point on it.

### Changed

- **`Leg.geometry` and `TripDetails.geometry` decode at precision 1e6**, the precision the router encodes them at:
  points land within about 0.1 m instead of 1 m, so a stop's point on the line (`geometryIndex`) is where the
  router cut it. Earlier SDK versions misplace the lines of such a router.

## 1.3.1 - 2026-10-07

### Changed

- **Fields the contract requires are non-null**, as in the Kotlin, TypeScript and Swift SDKs: `Stop.lat`, `lon`;
  `LiveVehicle.tripId`, `latitude`, `longitude`; `ServiceAlert.id`. Their constructor parameters are `required`.

## 1.3.0 - 2026-10-07

Targets Spider API contract `1.3`.

### Breaking

- **`realtime.delays(serviceDate, tripIds)` takes one service date** and calls
  `GET /realtime/v1/delays?serviceDate=…&tripIds=…`. `delaysByServiceDate`, `pollDelaysByServiceDate` and
  `ServiceDateDelays` are removed; `pollDelays(serviceDate, tripIds)` takes the same arguments in the same order.
- **`TripDelays` is flat**: `serviceDate`, `delays`, `missing`, `freshness`; `delayFor(tripId)` drops its date.
  `TripDelay.tripId` is non-null.
- **Delays validate before sending**: no ids is `tripIds is required`, a blank id `tripIds is invalid`, more than
  50 distinct ids `tripIds is out of range` (all `badRequest`, field `tripIds`). The ids are de-duplicated and
  sorted, so equal requests share one URL and its CDN cache.
- **`SpiderErrorCode.queryRetired` is removed.** A 410 or a `query_retired` body is no longer special-cased.
- **`RoutingErrorCode.noTransitConnectionInSearchWindow` and `outsideBounds` are removed**; the API no longer
  sends them.
- **Exact nullability.** Fields the API always sends are non-null: `Leg.fromName`, `toName`, `distanceMeters`;
  `Itinerary.start`, `end`, `waitingTimeSeconds`; `Route.searchDateTime`; `Departure.realtimeTimeEpochMs`,
  `tripGtfsId`, `routeGtfsId`, `stopGtfsId`; `TripStop.lat`, `lon` and the four stop times;
  `TripDetails.routeGtfsId`. Fields the API may null stay nullable.
- **`Leg.durationSeconds` is an `int`**, like `Itinerary.durationSeconds`.
- **`FeedFreshness.staleSeconds` is an `int`.**

### Changed

- **Realtime ids are feed-prefixed** (`<feedId>:<id>`), exactly as routing returns them, and are sent and
  returned untouched.

## 1.2.0 - 2026-10-06

Targets Spider API contract `1.2`.

**Hard cut.** Contract `1.2` moves routing from persisted GraphQL queries to REST and every customer path
under `/v1`. SDK 1.1 and earlier stop working against it: the API no longer serves their paths. The public API
keeps its shape.

### Changed

- **`plan`, `planStream`, `departures` and `trip` call the REST operations** `POST /routing/v1/plan`,
  `/routing/v1/plan-stream`, `/routing/v1/departures` and `/routing/v1/trip` with the contract's JSON bodies.
  The public routing API (`PlanOptions`, `Route`, `Departure`, `TripDetails`, `PlanStreamEvent`) keeps its
  shape.
- **Stops and realtime calls use the `/v1` paths**: `POST /stops/v1/search`, `GET /realtime/v1/vehicles`,
  `GET /realtime/v1/vehicles/by-trip/{id}`, `POST /realtime/v1/delays` and `GET /realtime/v1/alerts`.
- **`SpiderErrorCode.queryRetired` is any HTTP 410** on every surface, or a body whose `code` (or gateway
  `error`) is `query_retired`, whatever the status. The message is the body's.
- **`SpiderError.field` on a 400 is the body's `field`**, else the dot path the message names
  (`<path> is required`, `is invalid`, `is out of range` or `is not allowed`), e.g.
  `preferences.transit.transfer.maximumTransfers`. A member the API does not take is `<path> is not allowed`.
- **A plan-limit refusal is read from the body's `code`, else its `error`.**
- **A via visit waits at most 1 h** (`minimumWaitSeconds` 0–3600, was 0–86400), as the API takes. Outside that
  the plan fails as `badRequest` with field `via.visit.minimumWaitTime`, without a request.
- **A coordinate via visit fails before sending.** `ViaLocation.visit(Location.coordinate(...))` is
  `badRequest` with message `via is invalid` and field `via`, the answer the API already gave; a visit takes a
  stop.
- **`planStream` ignores event names it doesn't know**, so the API can add events. A stream cut before its
  paging info, whether it ends or the connection drops, ends with a `PlanStreamFailure` (`network`). Nothing
  follows the terminal `PlanStreamDone` or `PlanStreamFailure`. A non-2xx answer before the stream maps like
  the one-shot calls.
- **A large response is decoded off the UI isolate.** A body of 50 KB or more is decoded and mapped (plan
  polylines included) on a background isolate, so a Flutter UI never spends a frame on it. Web decodes inline.

### Deprecated

- **`RouteEdge.cursor`** is always `"NoCursor"`; page with `Route.pageInfo` through `planNext` /
  `planPrevious`.
- **`Itinerary.accessibilityScore` and `Leg.accessibilityScore`** are always null.

### Removed (breaking)

- The persisted-query transport, and the `persisted_query_rejected` `serverCode` on a 403, which the API no
  longer sends: a 403 that isn't a plan-limit refusal is `unauthorized`, like any other. No public symbol is
  removed.

## 1.1.0 - 2026-10-05

Targets Spider API contract `1.1`.

### Added

- **`PlanOptions.reliability`** for `plan` and `planStream`: each arrival is planned with the trip's typical
  delay at the stop from the environment's realtime history, the median at `Reliability.standard`, the 70th
  percentile at `safe` and the 90th at `verySafe`. Boarding keeps the scheduled departure, and a trip with live
  realtime uses its realtime times. Left null, the plan follows the timetable and no `reliability` is sent.
- **`Leg.typicalArrivalDelay`**: the delay planned into the leg's arrival; null without `reliability` or when
  the trip has no delay history.
- **`Departure.typicalDelay` and `TripStop.typicalDelay`**: the median delay at the stop for that trip on the
  service date's day type; null when there is no history.
- **`Leg.interlineWithPreviousLeg`**: the rider stays on the same vehicle from the previous leg as it carries on
  as another trip, often under another line. That change isn't counted in `numberOfTransfers`.

### Changed

- `plan`, `planStream`, `departures` and `trip` send the contract `1.1` persisted queries. The `1.0` queries
  stay served until 2027-07-01, so earlier SDK versions keep working until then.

## 1.0.0 - 2026-10-01

Targets Spider API contract `1.0`. The first stable release: from here on, breaking changes need a new major.

### Changed

- **`planStream` / `planStreamNext` / `planStreamPrevious` require `targetResults:` and `maxWindowMinutes:`.**
  There is no SDK default; `maxWindowMinutes` must be at least 120.
- **`WheelchairBoarding` and `BikesAllowed` gain `unknown`**, so every decoded enum (`TransitMode`,
  `OccupancyStatus`, `RealtimeState`, `RoutingErrorCode`, `InputField`, `WheelchairBoarding`, `BikesAllowed`)
  maps a value this SDK version doesn't know to `unknown` instead of `null`. `NO_INFORMATION` /
  `NO_DATA_AVAILABLE` stay `null`. An exhaustive `switch` on either enum needs the `unknown` case.
- **HTTP 400 is `SpiderErrorCode.badRequest`** on every surface (it was `unknown`), with `SpiderError.field`
  set when the server's message names the input.
- **Invalid input is rejected before any request**, as `badRequest` naming only the field (e.g.
  `maxWindow is out of range`) with `field` set: a stream window under 120 minutes, a departures
  `timeRangeSeconds` outside (0, 86400], more than 50 realtime trip ids across all service dates, a malformed
  `serviceDate` on `trip` or `delays` / `delaysByServiceDate`, a stop-search `limit` outside 1–50, a via
  pass-through without 1–10 stop ids, or a visit wait outside 0–86400 s. Nothing is clamped.
- **Departures always send 30 departures over 24 h** unless told otherwise (`timeRangeSeconds` is a non-null
  `int`), and **stop search always sends `limit`** (20 unless told otherwise; `StopFilter.limit` and the
  `limit` of `near` / `within` are non-null `int`s).
- A plan stream the gateway rejects before routing (e.g. a missing variable) fails as `badRequest` naming the
  field, like the batch call.
- An unknown persisted-query id (403 `persisted_query_rejected`) stays `unauthorized` and keeps the gateway's
  message.

### Added

- **`SpiderErrorCode.queryRetired`** for a persisted query the API no longer serves (HTTP 410). It used to
  arrive as `unauthorized`. An exhaustive `switch` on `SpiderErrorCode` needs the new case.
- **`SpiderErrorCode.planningLimitReached`** when the project has reached its plan's trip planning limit. Trip
  planning (`plan`, `planStream`) is refused and the other calls still work.
- **`SpiderErrorCode.agreementInactive`** when the project has no active agreement. Every call made with the
  key is refused.
  Both come from the response body's code whatever the HTTP status, on every surface (including a plan stream
  refused before it starts), with `httpStatus` and `serverCode` set. A `vehicleForTrip` 404 that carries one
  is that error, not "no vehicle". The message is the body's; when the body has none, it is
  `trip planning limit reached` or `agreement is not active`. A 403 without one of these codes stays
  `unauthorized`. An exhaustive `switch` on `SpiderErrorCode` needs both cases.
- **Display fields.** `Leg`: `routeGtfsId`, `routeColor`, `routeTextColor`, `fromPlatformCode`,
  `toPlatformCode`, `fromZoneId`, `toZoneId`. `Departure`: `routeGtfsId`, `routeColor`, `routeTextColor`,
  `stopGtfsId`, `platformCode`, `wheelchairAccessible`. `TripDetails`: `routeGtfsId`, `routeColor`,
  `routeTextColor`, `wheelchairAccessible`. `TripStop`: `platformCode`, `zoneId`. Colours are the feed's GTFS
  hex without `#`.
- **`Departure.serviceDate` and `TripDetails.serviceDate`** (ISO `YYYY-MM-DD`), to scope a realtime delay
  lookup or a `trip(serviceDate:)` call.
- **`PlanStreamDone.routingErrors`**, like `Route.routingErrors`. A `locationNotFound` names
  `InputField.from`, `to` or `via`.
- **Stops:** `Stop.code`, `Stop.locationType`, `Stop.wheelchairBoarding`, `Stop.modes`, and
  `StopFilter.modes` (stops served by at least one of the modes). Search text also matches a stop's code, town
  and district.

### Removed (breaking)

- `SpiderContractMismatchError`: a gateway declaring another contract major is no longer an error, so every
  call reports its failures through `SpiderResult`.
- The departures filter that dropped rows whose headsign equals the stop name.

## 0.7.1 - 2026-09-25

Targets Spider API contract `0.7`.

### Changed

- **`SpiderRouting.planStream(...)` streams the initial window only** and emits a three-variant
  `Stream<PlanStreamEvent>`: `PlanStreamResult(itineraries)` for each batch of finalized itineraries, a
  terminal `PlanStreamDone(pageInfo)` carrying the continuation `RoutePageInfo`
  (`endCursor`/`startCursor`/`hasNextPage`/`hasPreviousPage`), or a terminal `PlanStreamFailure(error)`.
- **Continue a stream with `planStreamNext(options, after:)` / `planStreamPrevious(options, before:)`** — each
  repeats `planStream`'s parameters plus a raw cursor `String` read off `PlanStreamDone.pageInfo`. `planStream`
  no longer takes `after`/`before`.

### Removed (breaking)

- **`planUntil` / `planNextUntil` / `planPreviousUntil`** — the client-side window-walkers. Drive continuation
  from `PlanStreamDone.pageInfo` (stream) or `planNext` / `planPrevious` (batch) instead.
- **`PlanStreamChunk` and `PlanStreamPage`**, folded into `PlanStreamResult` and `PlanStreamDone`; the internal
  sweep telemetry (`frontierSeconds`/`found`/`finalized`, `iterations`/`windowSeconds`/`resultCount`/
  `stoppedBy`) is no longer surfaced.

## 0.7.0 - 2026-09-24

Targets Spider API contract `0.7`. Brings the Dart SDK to parity with the reference SDK.

### Added

- **`SpiderRouting.planStream(...)`** — streams itineraries over Server-Sent Events as the router sweeps the
  search window forward, emitting a `Stream<PlanStreamEvent>` (`PlanStreamChunk` / `PlanStreamPage` /
  `PlanStreamDone`, or a terminal `PlanStreamFailure`) instead of one batched page. Cold and cancellable;
  `targetResults`/`maxWindowMinutes` pace the sweep, `after`/`before` continue from a prior page's cursors.
- **`SpiderClient.warmup()`** — pre-warms the connection to the environment's API host with one `GET /ping`
  (authenticated with the client apikey), so the first trip-planning call rides an already-open TLS
  connection. Best-effort and never throws; returns the measured round-trip `Duration`.
- **`Leg` realtime fields** — `startEstimated`/`endEstimated`, `startDelay`/`endDelay`, `isRealtime`,
  `realtimeState`, and `serviceDate` (the GTFS service date to scope a delay lookup by), plus `fromGtfsId`/
  `toGtfsId`. Surfaced by both `plan` and `planStream`.

### Changed

- **Realtime delays are now grouped by service date.** `realtime.delays(tripIds, serviceDate)` and
  `realtime.delaysByServiceDate({serviceDate: tripIds})` POST a grouped query so the same trip id on two
  service dates resolves to two distinct instances; look one up with `TripDelays.delayFor(tripId,
  serviceDate)`. `TripDelays.groups` replaces the flat `delays`/`missing`. `pollDelays` mirrors the change.
  The flat `delays(tripIds)` is removed.

### Fixed

- `maxTransfers` now maps to the router's boarding count (`maximumTransfers = transfers + 1`). The router
  indexes legs with leg 0 as the initial access (walk, or nothing), so passing the caller's transfer count
  verbatim made `maxTransfers` 0 and 1 behave identically. Now `0` means direct, `1` allows one transfer.

## 0.1.1 - 2026-08-26

**Breaking:** `searchWindow` is now required on plan requests (the gateway enforces the
updated contract, and older persisted-query ids are rejected with 403).

- Persisted queries updated to the current published contract.
- Server-side validation failures now surface as `SpiderErrorCode.badRequest`.

## 0.1.0 - 2026-08-22

Initial public pre-release; targets Spider API contract `0.1`.

This is a pre-1.0 release: the API surface may change without a major-version
bump until 1.0.0. Pin an exact version if you need stability.

Covered surfaces:

- **Trip planning** (`planConnection`) — itineraries with paging.
- **Stop departures** — upcoming departures for a stop.
- **Single-trip lookup** — a trip's stops and times.
- **Stop search** — free-text/autocomplete and geographic (nearest, radius,
  bounding box) queries, plus lookup by GTFS id.
- **Realtime** (poll-based) — vehicle positions, delays, and service alerts.
