/// The Dart SDK for the Spider transit API — trip planning, stop and place search, and live realtime data behind one
/// typed client.
library;

export 'src/client.dart'
    show SpiderClient, SpiderClientOptions, FeatureOptions, AutoRetryOptions;
export 'src/enums.dart';
export 'src/errors.dart' show SpiderError, SpiderErrorCode;
export 'src/location.dart';
export 'src/parent_station.dart';
export 'src/plan_stream_event.dart';
export 'src/polyline.dart' show LatLon;
export 'src/places.dart' show SpiderPlaces, PlaceHit, PlaceType;
export 'src/realtime.dart';
export 'src/result.dart';
export 'src/routing.dart'
    show
        SpiderRouting,
        Route,
        RouteEdge,
        Itinerary,
        Leg,
        RoutePageInfo,
        RoutingError,
        Departure,
        StopDepartures,
        TripStop,
        TripDetails,
        TripContinuation,
        EstimatedDelays,
        LevelDelays,
        PlanOptions,
        RoutePreferences;
export 'src/stops.dart'
    show SpiderStops, Stop, StopFilter, GeoPoint, GeoBoundingBox;
export 'src/transport.dart'
    show
        SpiderHttpClient,
        SpiderHttpRequest,
        SpiderHttpResponse,
        SpiderHttpStreamedResponse,
        DefaultSpiderHttpClient;
export 'src/trip_vehicle.dart';
