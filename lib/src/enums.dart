// The public, consumer-facing enums. They map from the raw wire strings via `fromWire`: a value this SDK
// doesn't know maps to `.unknown`, so a producer adding a value never breaks decoding. The wire's
// "no information" values (`NO_INFORMATION`, `NO_DATA_AVAILABLE`) map to null, like an absent value.

/// A transit or street mode. Unrecognized values map to [TransitMode.unknown].
enum TransitMode {
  airplane('AIRPLANE'),
  bicycle('BICYCLE'),
  bus('BUS'),
  cableCar('CABLE_CAR'),
  car('CAR'),
  carpool('CARPOOL'),
  coach('COACH'),
  ferry('FERRY'),
  flex('FLEX'),
  flexible('FLEXIBLE'),
  funicular('FUNICULAR'),
  gondola('GONDOLA'),
  legSwitch('LEG_SWITCH'),
  monorail('MONORAIL'),
  rail('RAIL'),
  scooter('SCOOTER'),
  snowAndIce('SNOW_AND_ICE'),
  subway('SUBWAY'),
  taxi('TAXI'),
  tram('TRAM'),
  transit('TRANSIT'),
  trolleybus('TROLLEYBUS'),
  walk('WALK'),
  unknown('UNKNOWN');

  const TransitMode(this.wire);
  final String wire;

  static TransitMode? fromWire(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return TransitMode.unknown;
  }
}

/// Whether a wheelchair user can board: at a stop, or on a trip's vehicle. Unrecognized values map to
/// [WheelchairBoarding.unknown]; `NO_INFORMATION` maps to null.
enum WheelchairBoarding {
  possible('POSSIBLE'),
  notPossible('NOT_POSSIBLE'),
  unknown('UNKNOWN');

  const WheelchairBoarding(this.wire);
  final String wire;

  static WheelchairBoarding? fromWire(String? value) {
    if (value == null || value == 'NO_INFORMATION') return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return WheelchairBoarding.unknown;
  }
}

/// Whether bikes are allowed on a trip. Unrecognized values map to [BikesAllowed.unknown];
/// `NO_INFORMATION` maps to null.
enum BikesAllowed {
  allowed('ALLOWED'),
  notAllowed('NOT_ALLOWED'),
  unknown('UNKNOWN');

  const BikesAllowed(this.wire);
  final String wire;

  static BikesAllowed? fromWire(String? value) {
    if (value == null || value == 'NO_INFORMATION') return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return BikesAllowed.unknown;
  }
}

/// GTFS-RT vehicle occupancy. Unrecognized values map to [OccupancyStatus.unknown]; `NO_DATA_AVAILABLE` maps
/// to null.
enum OccupancyStatus {
  empty('EMPTY'),
  manySeatsAvailable('MANY_SEATS_AVAILABLE'),
  fewSeatsAvailable('FEW_SEATS_AVAILABLE'),
  standingRoomOnly('STANDING_ROOM_ONLY'),
  crushedStandingRoomOnly('CRUSHED_STANDING_ROOM_ONLY'),
  full('FULL'),
  notAcceptingPassengers('NOT_ACCEPTING_PASSENGERS'),
  notBoardable('NOT_BOARDABLE'),
  unknown('UNKNOWN');

  const OccupancyStatus(this.wire);
  final String wire;

  static OccupancyStatus? fromWire(String? value) {
    if (value == null || value == 'NO_DATA_AVAILABLE') return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return OccupancyStatus.unknown;
  }
}

/// The realtime state of a departure/leg. Unrecognized values map to [RealtimeState.unknown].
enum RealtimeState {
  added('ADDED'),
  canceled('CANCELED'),
  modified('MODIFIED'),
  scheduled('SCHEDULED'),
  updated('UPDATED'),
  unknown('UNKNOWN');

  const RealtimeState(this.wire);
  final String wire;

  static RealtimeState? fromWire(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return RealtimeState.unknown;
  }
}

/// Whether and how a rider boards or alights at a stop (GTFS `pickup_type` / `drop_off_type`). Unrecognized
/// values map to [PickupDropoffType.unknown].
enum PickupDropoffType {
  /// Regularly, as scheduled (GTFS 0, or the field left empty).
  scheduled('SCHEDULED'),

  /// Not at all (GTFS 1).
  none('NONE'),

  /// Only after phoning the agency (GTFS 2).
  callAgency('CALL_AGENCY'),

  /// Only by arranging it with the driver: a stop on request (GTFS 3).
  coordinateWithDriver('COORDINATE_WITH_DRIVER'),
  unknown('UNKNOWN');

  const PickupDropoffType(this.wire);
  final String wire;

  static PickupDropoffType fromWire(String value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return PickupDropoffType.unknown;
  }
}

/// Why the router declined the plan or found no transit route. Unrecognized values map to
/// [RoutingErrorCode.unknown].
enum RoutingErrorCode {
  /// A stop id resolves to no stop or station ([InputField.from], [InputField.to] or [InputField.via]), or a
  /// coordinate has no street near enough to link to ([InputField.from] or [InputField.to]).
  locationNotFound('LOCATION_NOT_FOUND'),

  /// A direct-only plan found no walk (no [InputField]).
  noDirectModeConnection('NO_DIRECT_MODE_CONNECTION'),

  /// No stop is in walking range of the origin ([InputField.from]) or the destination ([InputField.to]).
  noStopsInRange('NO_STOPS_IN_RANGE'),

  /// The origin and the destination lie in parts of the transit network that no trip connects (no
  /// [InputField]).
  noTransitConnection('NO_TRANSIT_CONNECTION'),

  /// The transit search ran but found no transit itinerary leaving inside the search window
  /// ([InputField.dateTime]).
  noTransitConnectionInSearchWindow('NO_TRANSIT_CONNECTION_IN_SEARCH_WINDOW'),

  /// A coordinate lies outside the area the router covers ([InputField.from] or [InputField.to]).
  outsideBounds('OUTSIDE_BOUNDS'),

  /// The date is outside what the feed covers ([InputField.dateTime]).
  outsideServicePeriod('OUTSIDE_SERVICE_PERIOD'),

  /// The origin and destination are the same stop, a station and one of its own platforms, identical
  /// coordinates or coordinates that snap to the same street point, or every transit itinerary the search found
  /// was dropped as worse than walking (no [InputField]).
  walkingBetterThanTransit('WALKING_BETTER_THAN_TRANSIT'),
  unknown('UNKNOWN');

  const RoutingErrorCode(this.wire);
  final String wire;

  static RoutingErrorCode fromWire(String? value) {
    if (value == null) return RoutingErrorCode.unknown;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return RoutingErrorCode.unknown;
  }
}

/// Which input a routing error refers to. Unrecognized values map to [InputField.unknown].
enum InputField {
  /// The requested departure or arrival time.
  dateTime('DATE_TIME'),

  /// The origin, e.g. an unknown origin stop id ([RoutingErrorCode.locationNotFound]) or a coordinate outside
  /// the router's area ([RoutingErrorCode.outsideBounds]).
  from('FROM'),

  /// The destination, e.g. an unknown destination stop id ([RoutingErrorCode.locationNotFound]) or a coordinate
  /// outside the router's area ([RoutingErrorCode.outsideBounds]).
  to('TO'),

  /// A via location, e.g. an unknown via stop id ([RoutingErrorCode.locationNotFound]).
  via('VIA'),
  unknown('UNKNOWN');

  const InputField(this.wire);
  final String wire;

  static InputField? fromWire(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return InputField.unknown;
  }
}

/// The delay level used for planning (plan) and for the typical delays and level times (departures, trip): a
/// percentile of the trip's recorded delay, how late it arrives for an arrival and how early it departs for a
/// departure.
enum Reliability {
  /// The median (p50).
  standard('STANDARD'),

  /// The 70th percentile (p70).
  safe('SAFE'),

  /// The 90th percentile (p90).
  verySafe('VERY_SAFE');

  const Reliability(this.wire);
  final String wire;
}
