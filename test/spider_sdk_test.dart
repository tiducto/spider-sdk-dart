import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:spider_sdk/spider_sdk.dart';
import 'package:spider_sdk/src/contract/contract_version.dart'
    show contractVersion;
import 'package:spider_sdk/src/contract/routing.dart' as wire;
import 'package:spider_sdk/src/polyline.dart' show decodePolyline;
import 'package:spider_sdk/src/routing.dart' show parsePlanStreamRecord;
import 'package:spider_sdk/src/version.dart' show sdkVersion;
import 'package:test/test.dart';

class MockHttpClient implements SpiderHttpClient {
  final List<SpiderHttpRequest> requests = [];
  final SpiderHttpResponse Function(SpiderHttpRequest) handler;
  final SpiderHttpStreamedResponse Function(SpiderHttpRequest)? streamHandler;
  MockHttpClient(this.handler, {this.streamHandler});

  @override
  Future<SpiderHttpResponse> send(SpiderHttpRequest request) async {
    requests.add(request);
    return handler(request);
  }

  @override
  Future<SpiderHttpStreamedResponse> sendStreaming(
      SpiderHttpRequest request) async {
    requests.add(request);
    final handle = streamHandler;
    if (handle == null) {
      throw StateError('no stream handler configured for this mock');
    }
    return handle(request);
  }
}

SpiderHttpResponse resp(String body,
    {int status = 200, String? contractVersion = '0.1'}) {
  final headers = <String, String>{};
  if (contractVersion != null) {
    headers['x-spider-contract-version'] = contractVersion;
  }
  return SpiderHttpResponse(status, headers, body);
}

(SpiderClient, MockHttpClient) makeClient(
    SpiderHttpResponse Function(SpiderHttpRequest) handler) {
  final mock = MockHttpClient(handler);
  final client = SpiderClient('https://env.api.example.com', 'secret-key',
      SpiderClientOptions(httpClient: mock));
  return (client, mock);
}

Map<String, dynamic> bodyOf(SpiderHttpRequest req) =>
    jsonDecode(req.body!) as Map<String, dynamic>;

(SpiderClient, MockHttpClient) makeStreamClient(int status, String body,
    {String contentType = 'text/event-stream'}) {
  final mock = MockHttpClient((_) => resp('{}'),
      streamHandler: (_) => SpiderHttpStreamedResponse(status,
          {'content-type': contentType}, Stream.value(utf8.encode(body))));
  final client = SpiderClient('https://env.api.example.com', 'secret-key',
      SpiderClientOptions(httpClient: mock));
  return (client, mock);
}

const stopsAB =
    PlanOptions(origin: Location.stop('A'), destination: Location.stop('B'));

// Contract 1.9 response builders: every member is required (nullable ones explicitly null), so a fixture
// spreads its overrides over a complete base.
typedef Json = Map<String, dynamic>;

Json stopJson(String gtfsId, [Json o = const {}]) => {
      'gtfsId': gtfsId,
      'wheelchairBoarding': 'NO_INFORMATION',
      'platformCode': '1',
      'zoneId': 'P',
      ...o,
    };

Json routeJson(String gtfsId, [Json o = const {}]) => {
      'gtfsId': gtfsId,
      'shortName': '12',
      'longName': 'Line 12',
      'color': 'FF0000',
      'textColor': 'FFFFFF',
      ...o,
    };

Json legJson([Json o = const {}]) => {
      'mode': 'BUS',
      'start': {'scheduledTime': '2026-08-21T10:00:00Z', 'estimated': null},
      'end': {'scheduledTime': '2026-08-21T10:15:00Z', 'estimated': null},
      'typicalArrivalDelay': 0,
      'typicalDepartureDelay': 0,
      'typicalStartArrivalDelay': 0,
      'realtimeState': 'SCHEDULED',
      'realTime': false,
      'serviceDate': '2026-08-21',
      'from': {'name': 'A', 'stop': stopJson('1:S1'), 'stopPosition': null},
      'to': {'name': 'B', 'stop': stopJson('1:S2'), 'stopPosition': null},
      'route': routeJson('1:R12'),
      'headsign': 'Downtown',
      'distance': 1500.0,
      'duration': 900,
      'trip': {'gtfsId': '1:T1', 'bikesAllowed': 'NO_INFORMATION'},
      'pickupType': 'SCHEDULED',
      'dropoffType': 'SCHEDULED',
      'interlineWithPreviousLeg': false,
      'legGeometry': {'points': '_izlhA~rlgdF'},
      'vehicle': null,
      ...o,
    };

Json itineraryJson(List<Json> legs, [Json o = const {}]) => {
      'start': '2026-08-21T10:00:00Z',
      'end': '2026-08-21T10:30:00Z',
      'duration': 1800,
      'waitingTime': 0,
      'numberOfTransfers': legs.length > 1 ? legs.length - 1 : 0,
      'legs': legs,
      ...o,
    };

Json pageInfoJson([Json o = const {}]) => {
      'startCursor': 'c0',
      'endCursor': 'c1',
      'hasNextPage': false,
      'hasPreviousPage': false,
      'searchWindowUsed': 'PT60M',
      ...o,
    };

String planJson(
        {List<Json> itineraries = const [],
        Json pageInfo = const {},
        List<Json> routingErrors = const []}) =>
    jsonEncode({
      'itineraries': itineraries,
      'pageInfo': pageInfoJson(pageInfo),
      'routingErrors': routingErrors,
      'searchDateTime': '2026-08-21T10:00:00Z',
    });

String chunkJson(List<Json> itineraries) => jsonEncode({
      'frontier': 1800,
      'found': itineraries.length,
      'finalized': itineraries.length,
      'results': itineraries,
    });

String streamPageInfoJson(
        [Json o = const {}, List<Json> routingErrors = const []]) =>
    jsonEncode({...pageInfoJson(o), 'routingErrors': routingErrors});

Json stoptimeJson(String tripId, [Json o = const {}]) => {
      'serviceDay': 1784066400,
      'serviceDate': '2026-07-15',
      'scheduledDeparture': 36000,
      'realtimeDeparture': 36000,
      'realtime': false,
      'realtimeState': 'SCHEDULED',
      'typicalArrivalDelay': 0,
      'typicalDepartureDelay': 0,
      'levelArrival': null,
      'levelDeparture': null,
      'pickupType': 'SCHEDULED',
      'dropoffType': 'SCHEDULED',
      'stopPosition': null,
      'headsign': 'Airport',
      'stop': {'gtfsId': '1:ST-P1', 'platformCode': '1'},
      'trip': {
        'gtfsId': tripId,
        'bikesAllowed': 'NO_INFORMATION',
        'wheelchairAccessible': 'NO_INFORMATION',
        'route': routeJson('1:R12', {'mode': 'BUS'}),
      },
      'vehicle': null,
      ...o,
    };

String departuresJson(List<Json> stoptimes, [Json o = const {}]) => jsonEncode({
      'stop': {
        'gtfsId': '1:ST',
        'name': 'Central',
        'wheelchairBoarding': null,
        'stoptimesWithoutPatterns': stoptimes,
        ...o,
      }
    });

Json tripStoptimeJson(String stopId,
        [Json o = const {}, Json stop = const {}]) =>
    {
      'serviceDay': 1787263200,
      'scheduledArrival': 36000,
      'scheduledDeparture': 36000,
      'realtimeArrival': 36000,
      'realtimeDeparture': 36000,
      'realtime': false,
      'realtimeState': 'SCHEDULED',
      'typicalArrivalDelay': 0,
      'typicalDepartureDelay': 0,
      'levelArrival': null,
      'levelDeparture': null,
      'pickupType': 'SCHEDULED',
      'dropoffType': 'SCHEDULED',
      'stopPosition': null,
      'geometryIndex': null,
      'stop': {
        'gtfsId': stopId,
        'name': 'A',
        'lat': 49.19,
        'lon': 16.61,
        'wheelchairBoarding': 'NO_INFORMATION',
        'platformCode': '1',
        'zoneId': 'P',
        ...stop,
      },
      ...o,
    };

String tripJson(List<Json> stoptimes, [Json o = const {}]) => jsonEncode({
      'trip': {
        'gtfsId': '1:T1',
        'directionId': '0',
        'tripHeadsign': 'Airport',
        'bikesAllowed': 'NO_INFORMATION',
        'wheelchairAccessible': 'NO_INFORMATION',
        'route': routeJson('1:R12', {'mode': 'BUS'}),
        'stoptimesForDate': stoptimes,
        'tripGeometry': null,
        'vehicle': null,
        ...o,
      }
    });

final emptyPlanBody = planJson();

final planBody = planJson(itineraries: [
  itineraryJson([
    legJson({
      'from': {
        'name': 'A',
        'stop': stopJson('1:S1', {'wheelchairBoarding': 'POSSIBLE'})
      },
      'to': {
        'name': 'B',
        'stop': stopJson('1:S2', {
          'wheelchairBoarding': 'NOT_POSSIBLE',
          'platformCode': 'B2',
          'zoneId': '0'
        })
      },
      'trip': {'gtfsId': '1:T1', 'bikesAllowed': 'ALLOWED'},
      'legGeometry': {'points': '_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI'},
    })
  ], {
    'waitingTime': 120,
    'numberOfTransfers': 1
  })
], pageInfo: {
  'hasNextPage': true,
  'startCursor': 'c1',
  'endCursor': 'c1'
});

final pageInfoFrame = 'event: pageInfo\ndata: ${streamPageInfoJson()}\n\n';

void main() {
  group('routing', () {
    test('plan posts the REST body with headers and maps the route', () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      final result = await client.routing.plan(const PlanOptions(
        origin: Location.coordinate(49.19, 16.61),
        destination: Location.coordinate(49.22, 16.52),
      ));
      expect(result, isA<Success<Route>>());
      final route = (result as Success<Route>).value;
      expect(route.edges.length, 1);
      expect(route.edges[0].cursor, 'NoCursor');
      expect(route.edges[0].itinerary.accessibilityScore, isNull);
      expect(route.searchDateTime, '2026-08-21T10:00:00Z');
      final leg = route.edges[0].itinerary.legs[0];
      expect(leg.accessibilityScore, isNull);
      expect(leg.mode, TransitMode.bus);
      expect(leg.fromWheelchair, WheelchairBoarding.possible);
      expect(leg.toWheelchair, WheelchairBoarding.notPossible);
      expect(leg.bikesAllowed, BikesAllowed.allowed);
      expect(leg.geometry.length, 3);
      expect(leg.routeGtfsId, '1:R12');
      expect(leg.routeColor, 'FF0000');
      expect(leg.routeTextColor, 'FFFFFF');
      expect(leg.fromPlatformCode, '1');
      expect(leg.toPlatformCode, 'B2');
      expect(leg.fromZoneId, 'P');
      expect(leg.toZoneId, '0');
      expect(route.pageInfo.hasNextPage, true);

      final req = mock.requests[0];
      expect(req.uri.path, '/routing/v1/plan');
      expect(req.method, 'POST');
      expect(req.headers['apikey'], 'secret-key');
      expect(req.headers['x-spider-contract-version'], contractVersion);
      expect(req.headers['x-spider-sdk'], 'dart/$sdkVersion');
      expect(req.headers['content-type'], 'application/json');
      final body = bodyOf(req);
      expect(body.containsKey('id'), false);
      expect(body.containsKey('variables'), false);
      expect(body.containsKey('first'), false);
      expect(body.containsKey('last'), false);
      expect(body['searchWindow'], 'PT60M');
      expect((body['dateTime'] as Map)['earliestDeparture'], isNotNull);
      expect((body['dateTime'] as Map)['latestArrival'], isNull);
    });

    test('plan sends the contract PlanTripRequest body', () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(PlanOptions(
        origin: const Location.coordinate(49.19, 16.61),
        destination: const Location.stop('1:B'),
        departAt: DateTime.utc(2026, 10, 7, 6),
        via: const [
          ViaLocation.passThrough(['1:V']),
          ViaLocation.visit(Location.stop('1:W'), minimumWaitSeconds: 300),
        ],
        allowedTransitModes: const [TransitMode.bus],
        maxTransfers: 1,
        searchWindowMinutes: 90,
        wheelchairAccessible: true,
        reliability: Reliability.safe,
      ));
      expect(bodyOf(mock.requests.single), {
        'dateTime': {'earliestDeparture': '2026-10-07T06:00:00.000Z'},
        'origin': {
          'location': {
            'coordinate': {'latitude': 49.19, 'longitude': 16.61}
          }
        },
        'destination': {
          'location': {
            'stopLocation': {'stopLocationId': '1:B'}
          }
        },
        'searchWindow': 'PT90M',
        'via': [
          {
            'passThrough': {
              'stopLocationIds': ['1:V']
            }
          },
          {
            'visit': {
              'stopLocationIds': ['1:W'],
              'minimumWaitTime': 'PT300S'
            }
          },
        ],
        'modes': {
          'transit': {
            'transit': [
              {'mode': 'BUS'}
            ]
          }
        },
        'preferences': {
          'transit': {
            'transfer': {'maximumTransfers': 2}
          },
          'accessibility': {
            'wheelchair': {'enabled': true}
          },
        },
        'reliability': 'SAFE',
      });
    });

    test('plan with no filters omits modes/preferences (null-omission)',
        () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(const PlanOptions(
          origin: Location.stop('S1'), destination: Location.stop('S2')));
      final vars = bodyOf(mock.requests[0]);
      expect(vars.containsKey('modes'), false);
      expect(vars.containsKey('preferences'), false);
      expect(vars.containsKey('via'), false);
      expect(vars.containsKey('last'), false);
      expect(vars['searchWindow'], 'PT60M');
      final loc = (vars['origin'] as Map)['location'] as Map;
      expect((loc['stopLocation'] as Map)['stopLocationId'], 'S1');
    });

    test('plan maps modes, transfers, wheelchair, and search window', () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(const PlanOptions(
        origin: Location.coordinate(49.19, 16.61),
        destination: Location.coordinate(49.22, 16.52),
        allowedTransitModes: [
          TransitMode.bus,
          TransitMode.walk,
          TransitMode.tram
        ],
        // 2 transfers ⇒ wire maximumTransfers = 3 (the router counts boardings = transfers + 1).
        maxTransfers: 2,
        searchWindowMinutes: 30,
        wheelchairAccessible: true,
      ));
      final vars = bodyOf(mock.requests[0]);
      expect(vars['searchWindow'], 'PT30M');
      final transit =
          ((vars['modes'] as Map)['transit'] as Map)['transit'] as List;
      expect(transit.map((e) => (e as Map)['mode']).toList(),
          ['BUS', 'TRAM']); // WALK dropped
      final prefs = vars['preferences'] as Map;
      expect(
          (((prefs['transit'] as Map)['transfer']) as Map)['maximumTransfers'],
          3);
      expect(
          (((prefs['accessibility'] as Map)['wheelchair']) as Map)['enabled'],
          true);
    });

    group('excluded transit modes', () {
      PlanOptions modes(
              {List<TransitMode> allowed = const [],
              List<TransitMode> excluded = const []}) =>
          PlanOptions(
              origin: const Location.stop('A'),
              destination: const Location.stop('B'),
              allowedTransitModes: allowed,
              excludedTransitModes: excluded);

      test('plan sends them as modes.transit.exclude, without WALK/UNKNOWN',
          () async {
        final (client, mock) = makeClient((_) => resp(planBody));
        await client.routing.plan(modes(excluded: const [
          TransitMode.bus,
          TransitMode.walk,
          TransitMode.unknown,
          TransitMode.rail
        ]));
        expect(bodyOf(mock.requests.single)['modes'], {
          'transit': {
            'exclude': ['BUS', 'RAIL']
          }
        });
      });

      test('plan omits modes when nothing real is excluded', () async {
        for (final excluded in [
          const <TransitMode>[],
          const [TransitMode.walk, TransitMode.unknown],
        ]) {
          final (client, mock) = makeClient((_) => resp(planBody));
          await client.routing.plan(modes(excluded: excluded));
          expect(bodyOf(mock.requests.single).containsKey('modes'), isFalse,
              reason: '$excluded');
        }
      });

      test('an allow-list of only WALK beside an exclusion sends only exclude',
          () async {
        final (client, mock) = makeClient((_) => resp(planBody));
        final result = await client.routing.plan(modes(
            allowed: const [TransitMode.walk],
            excluded: const [TransitMode.tram]));
        expect(result, isA<Success<Route>>());
        expect(bodyOf(mock.requests.single)['modes'], {
          'transit': {
            'exclude': ['TRAM']
          }
        });
      });

      test(
          'plan rejects both lists as modes.transit is invalid without a '
          'request', () async {
        final (client, mock) = makeClient((_) => resp(planBody));
        final result = await client.routing.plan(modes(
            allowed: const [TransitMode.bus],
            excluded: const [TransitMode.tram]));
        final error = (result as Failure<Route>).error;
        expect(error.code, SpiderErrorCode.badRequest);
        expect(error.field, 'modes.transit');
        expect(error.message, 'modes.transit is invalid');
        expect(mock.requests, isEmpty);
      });

      test('planNext and planPrevious resend the exclusion', () async {
        final both =
            planJson(pageInfo: {'hasNextPage': true, 'hasPreviousPage': true});
        final (client, mock) = makeClient((_) => resp(both));
        final first = await client.routing
            .plan(modes(excluded: const [TransitMode.tram]));
        final route = (first as Success<Route>).value;
        await client.routing.planNext(route);
        await client.routing.planPrevious(route);
        expect(mock.requests.map((r) => bodyOf(r)['modes']).toList(), [
          for (var i = 0; i < 3; i++)
            {
              'transit': {
                'exclude': ['TRAM']
              }
            }
        ]);
      });
    });

    test('plan sends reliability only when set', () async {
      for (final (reliability, expected) in [
        (Reliability.standard, 'STANDARD'),
        (Reliability.safe, 'SAFE'),
        (Reliability.verySafe, 'VERY_SAFE'),
      ]) {
        final (client, mock) = makeClient((_) => resp(planBody));
        await client.routing.plan(PlanOptions(
            origin: const Location.stop('S1'),
            destination: const Location.stop('S2'),
            reliability: reliability));
        expect(bodyOf(mock.requests.single)['reliability'], expected);
      }
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(stopsAB);
      expect(bodyOf(mock.requests.single).containsKey('reliability'), false);
    });

    test('plan maps the typical arrival delay and the interline flag',
        () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({'typicalArrivalDelay': 90}),
          legJson(
              {'typicalArrivalDelay': null, 'interlineWithPreviousLeg': true}),
          legJson({
            'mode': 'WALK',
            'typicalArrivalDelay': null,
            'serviceDate': null,
            'route': null,
            'headsign': null,
            'trip': null,
          }),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('D'),
          reliability: Reliability.standard));
      final legs = (result as Success<Route>).value.edges.single.itinerary.legs;
      expect(legs[0].typicalArrivalDelay, const Duration(seconds: 90));
      expect(legs[0].interlineWithPreviousLeg, false);
      expect(legs[1].typicalArrivalDelay, isNull);
      expect(legs[1].interlineWithPreviousLeg, true);
      expect(legs[2].typicalArrivalDelay, isNull);
      expect(legs[2].interlineWithPreviousLeg, false);
    });

    test('plan maps the typical departure delay and the level times', () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({
            'start': {
              'scheduledTime': '2026-08-21T10:00:00Z',
              'estimated': null,
              'level': {'time': '2026-08-21T09:59:00Z', 'delay': '-PT1M'},
            },
            'end': {
              'scheduledTime': '2026-08-21T10:15:00Z',
              'estimated': null,
              'level': {'time': '2026-08-21T10:17:30Z', 'delay': 'PT2M30S'},
            },
            'typicalArrivalDelay': 150,
            'typicalDepartureDelay': -60,
          }),
          legJson({'typicalArrivalDelay': null, 'typicalDepartureDelay': null}),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('D'),
          reliability: Reliability.safe));
      final legs = (result as Success<Route>).value.edges.single.itinerary.legs;
      expect(legs[0].typicalDepartureDelay, const Duration(seconds: -60));
      expect(legs[0].startLevel, '2026-08-21T09:59:00Z');
      expect(legs[0].startLevelDelay, const Duration(minutes: -1));
      expect(legs[0].endLevel, '2026-08-21T10:17:30Z');
      expect(legs[0].endLevelDelay, const Duration(seconds: 150));
      expect(legs[1].typicalDepartureDelay, isNull);
      expect(legs[1].startLevel, isNull);
      expect(legs[1].startLevelDelay, isNull);
      expect(legs[1].endLevel, isNull);
      expect(legs[1].endLevelDelay, isNull);
    });

    test('plan maps the typical start arrival delay, null when absent',
        () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({'typicalStartArrivalDelay': 90}),
          legJson({'typicalStartArrivalDelay': null}),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('D'),
          reliability: Reliability.safe));
      final legs = (result as Success<Route>).value.edges.single.itinerary.legs;
      expect(legs[0].typicalStartArrivalDelay, const Duration(seconds: 90));
      expect(legs[1].typicalStartArrivalDelay, isNull);
    });

    test('plan maps the boarding and alighting stop positions', () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({
            'from': {'name': 'A', 'stop': stopJson('1:S1'), 'stopPosition': 2},
            'to': {'name': 'B', 'stop': stopJson('1:S2'), 'stopPosition': 5},
          }),
          legJson({
            'mode': 'WALK',
            'from': {'name': 'B', 'stop': null, 'stopPosition': null},
            'to': {'name': 'C', 'stop': null, 'stopPosition': null},
            'route': null,
            'trip': null,
          }),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(stopsAB);
      final legs = (result as Success<Route>).value.edges.single.itinerary.legs;
      expect((legs[0].fromStopPosition, legs[0].toStopPosition), (2, 5));
      expect((legs[1].fromStopPosition, legs[1].toStopPosition), (null, null));
    });

    test('plan maps the boarding and alighting pickup/dropoff types', () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({
            'pickupType': 'COORDINATE_WITH_DRIVER',
            'dropoffType': 'CALL_AGENCY',
          }),
          legJson({
            'mode': 'WALK',
            'route': null,
            'trip': null,
          }),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(stopsAB);
      final legs = (result as Success<Route>).value.edges.single.itinerary.legs;
      expect((
        legs[0].pickupType,
        legs[0].dropoffType
      ), (
        PickupDropoffType.coordinateWithDriver,
        PickupDropoffType.callAgency
      ));
      expect((legs[1].pickupType, legs[1].dropoffType),
          (PickupDropoffType.scheduled, PickupDropoffType.scheduled));
    });

    test('plan with arriveBy sets latestArrival', () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(PlanOptions(
        origin: const Location.stop('S1'),
        destination: const Location.stop('S2'),
        arriveBy:
            DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
      ));
      final dt = bodyOf(mock.requests[0])['dateTime'] as Map;
      expect(dt['latestArrival'], isNotNull);
      expect(dt['earliestDeparture'], isNull);
    });

    test('planNext sends the same body plus after', () async {
      final page2 = planJson(pageInfo: {
        'hasPreviousPage': true,
        'startCursor': 'c2',
        'endCursor': 'c2'
      });
      final (client, mock) = makeClient(
          (req) => resp(bodyOf(req)['after'] == 'c1' ? page2 : planBody));
      final first = await client.routing.plan(PlanOptions(
          origin: const Location.stop('A'),
          destination: const Location.stop('B'),
          departAt: DateTime.utc(2026, 10, 7, 6)));
      final next =
          await client.routing.planNext((first as Success<Route>).value);
      expect((next as Success<Route>).value.pageInfo.startCursor, 'c2');
      expect(bodyOf(mock.requests[1]),
          {...bodyOf(mock.requests[0]), 'after': 'c1'});
    });

    test('planPrevious sends the same body plus before', () async {
      final both =
          planJson(pageInfo: {'hasNextPage': true, 'hasPreviousPage': true});
      final (client, mock) = makeClient((_) => resp(both));
      final first = await client.routing.plan(PlanOptions(
          origin: const Location.stop('A'),
          destination: const Location.stop('B'),
          departAt: DateTime.utc(2026, 10, 7, 6)));
      await client.routing.planPrevious((first as Success<Route>).value);
      expect(bodyOf(mock.requests[1]),
          {...bodyOf(mock.requests[0]), 'before': 'c0'});
    });

    test('planNext and planPrevious repeat the reliability', () async {
      final both =
          planJson(pageInfo: {'hasNextPage': true, 'hasPreviousPage': true});
      final (client, mock) = makeClient((_) => resp(both));
      final first = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          reliability: Reliability.safe));
      final route = (first as Success<Route>).value;
      await client.routing.planNext(route);
      await client.routing.planPrevious(route);
      expect(mock.requests.map((r) => bodyOf(r)['reliability']).toList(),
          ['SAFE', 'SAFE', 'SAFE']);
      expect(bodyOf(mock.requests[1])['after'], 'c1');
      expect(bodyOf(mock.requests[2])['before'], 'c0');
    });

    test('http error becomes a failure with a mapped code', () async {
      final (client, _) = makeClient(
          (_) => resp('{"code":"boom","message":"nope"}', status: 503));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'), destination: Location.stop('B')));
      final error = (result as Failure<Route>).error;
      expect(error.code, SpiderErrorCode.server);
      expect(error.httpStatus, 503);
      expect(error.serverCode, 'boom');
    });

    test('a routing 400 is a badRequest naming the body field', () async {
      final (client, _) = makeClient((_) => resp(
          '{"code":"bad_request","message":"preferences.street.bicycle is not allowed",'
          '"field":"preferences.street.bicycle"}',
          status: 400));
      final result = await client.routing.plan(stopsAB);
      final error = (result as Failure<Route>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.httpStatus, 400);
      expect(error.serverCode, 'bad_request');
      expect(error.field, 'preferences.street.bicycle');
      expect(error.message,
          'POST /routing/v1/plan -> 400: preferences.street.bicycle is not allowed');
    });

    test('the body field wins over the field the message names', () async {
      final (client, _) = makeClient((_) => resp(
          '{"code":"bad_request","message":"after is invalid","field":"before"}',
          status: 400));
      final error =
          ((await client.routing.plan(stopsAB)) as Failure<Route>).error;
      expect(error.field, 'before');
    });

    test('a 200 body that is not the plan response is a failure', () async {
      final (client, _) = makeClient((_) => resp('{"data":null}'));
      final result = await client.routing.plan(stopsAB);
      expect(result, isA<Failure<Route>>());
    });

    test('plan sends the search window as given, without clamping', () async {
      final (client, mock) = makeClient((_) => resp(planBody));
      await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          searchWindowMinutes: 0));
      expect(bodyOf(mock.requests.single)['searchWindow'], 'PT0M');
    });

    test('plan maps LOCATION_NOT_FOUND on from, to and via', () async {
      final body = planJson(routingErrors: [
        for (final (field, description) in [
          ('FROM', 'unknown origin'),
          ('TO', 'unknown destination'),
          ('VIA', 'unknown via stop'),
        ])
          {
            'code': 'LOCATION_NOT_FOUND',
            'inputField': field,
            'description': description
          }
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          via: [
            ViaLocation.passThrough(['X'])
          ]));
      final errors = (result as Success<Route>).value.routingErrors;
      expect(errors.map((e) => e.code),
          everyElement(RoutingErrorCode.locationNotFound));
      expect(errors.map((e) => e.inputField),
          [InputField.from, InputField.to, InputField.via]);
    });

    test('plan maps every contract routing error code', () async {
      final codes = {
        'LOCATION_NOT_FOUND': RoutingErrorCode.locationNotFound,
        'NO_DIRECT_MODE_CONNECTION': RoutingErrorCode.noDirectModeConnection,
        'NO_STOPS_IN_RANGE': RoutingErrorCode.noStopsInRange,
        'NO_TRANSIT_CONNECTION': RoutingErrorCode.noTransitConnection,
        'NO_TRANSIT_CONNECTION_IN_SEARCH_WINDOW':
            RoutingErrorCode.noTransitConnectionInSearchWindow,
        'OUTSIDE_BOUNDS': RoutingErrorCode.outsideBounds,
        'OUTSIDE_SERVICE_PERIOD': RoutingErrorCode.outsideServicePeriod,
        'WALKING_BETTER_THAN_TRANSIT':
            RoutingErrorCode.walkingBetterThanTransit,
      };
      final body = planJson(routingErrors: [
        for (final code in codes.keys)
          {'code': code, 'inputField': null, 'description': code}
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(stopsAB);
      final errors = (result as Success<Route>).value.routingErrors;
      expect(errors.map((e) => e.code).toList(), codes.values.toList());
      expect(
          RoutingErrorCode.values.where((c) => c != RoutingErrorCode.unknown),
          unorderedEquals(codes.values));
    });

    test(
        'plan maps OUTSIDE_BOUNDS and NO_TRANSIT_CONNECTION_IN_SEARCH_WINDOW '
        'with their input fields', () async {
      final body = planJson(routingErrors: [
        {
          'code': 'OUTSIDE_BOUNDS',
          'inputField': 'TO',
          'description': 'outside the area'
        },
        {
          'code': 'NO_TRANSIT_CONNECTION_IN_SEARCH_WINDOW',
          'inputField': 'DATE_TIME',
          'description': 'nothing in the window'
        },
        {
          'code': 'NO_DIRECT_MODE_CONNECTION',
          'inputField': null,
          'description': 'no walk'
        },
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.plan(stopsAB);
      final errors = (result as Success<Route>).value.routingErrors;
      expect(errors.map((e) => (e.code, e.inputField)).toList(), [
        (RoutingErrorCode.outsideBounds, InputField.to),
        (
          RoutingErrorCode.noTransitConnectionInSearchWindow,
          InputField.dateTime
        ),
        (RoutingErrorCode.noDirectModeConnection, null),
      ]);
    });

    group('via limits', () {
      Future<(SpiderResult<Route>, MockHttpClient)> planVia(
          List<ViaLocation> via) async {
        final (client, mock) = makeClient((_) => resp(emptyPlanBody));
        final result = await client.routing.plan(PlanOptions(
            origin: const Location.stop('A'),
            destination: const Location.stop('B'),
            via: via));
        return (result, mock);
      }

      test('reject 0 or more than 10 stop ids without a request', () async {
        for (final count in [0, 11]) {
          final (result, mock) = await planVia(
              [ViaLocation.passThrough(List.generate(count, (i) => 'S$i'))]);
          final error = (result as Failure<Route>).error;
          expect(error.code, SpiderErrorCode.badRequest, reason: '$count');
          expect(error.field, 'via');
          expect(error.message, 'via is out of range');
          expect(mock.requests, isEmpty);
        }
      });

      test('reject a visit wait below 0 or above 1 h without a request',
          () async {
        for (final wait in [-1, 3601]) {
          final (result, mock) = await planVia([
            ViaLocation.visit(const Location.stop('V'),
                minimumWaitSeconds: wait)
          ]);
          final error = (result as Failure<Route>).error;
          expect(error.code, SpiderErrorCode.badRequest, reason: '$wait');
          expect(error.field, 'via.visit.minimumWaitTime', reason: '$wait');
          expect(error.message, 'via.visit.minimumWaitTime is out of range');
          expect(mock.requests, isEmpty);
        }
      });

      test('reject a coordinate visit as via is invalid without a request',
          () async {
        final (result, mock) = await planVia(
            [const ViaLocation.visit(Location.coordinate(49.2, 16.6))]);
        final error = (result as Failure<Route>).error;
        expect(error.code, SpiderErrorCode.badRequest);
        expect(error.field, 'via');
        expect(error.message, 'via is invalid');
        expect(mock.requests, isEmpty);
      });

      test('send 10 stop ids, a visit stop and a 1 h wait', () async {
        final (result, mock) = await planVia([
          ViaLocation.passThrough(List.generate(10, (i) => 'S$i')),
          ViaLocation.visit(const Location.stop('V'), minimumWaitSeconds: 3600),
          ViaLocation.visit(const Location.stop('W')),
        ]);
        expect(result, isA<Success<Route>>());
        final via = bodyOf(mock.requests.single)['via'] as List;
        expect(
            ((via[0] as Map)['passThrough'] as Map)['stopLocationIds'] as List,
            hasLength(10));
        expect((via[1] as Map)['visit'], {
          'stopLocationIds': ['V'],
          'minimumWaitTime': 'PT3600S'
        });
        expect((via[2] as Map)['visit'], {
          'stopLocationIds': ['W']
        });
      });

      test('send mixed visit and pass-through locations in order', () async {
        final (result, mock) = await planVia([
          ViaLocation.visit(const Location.stop('V'), minimumWaitSeconds: 120),
          const ViaLocation.passThrough(['P1', 'P2']),
          ViaLocation.visit(const Location.stop('W')),
        ]);
        expect(result, isA<Success<Route>>());
        expect(bodyOf(mock.requests.single)['via'], [
          {
            'visit': {
              'stopLocationIds': ['V'],
              'minimumWaitTime': 'PT120S'
            }
          },
          {
            'passThrough': {
              'stopLocationIds': ['P1', 'P2']
            }
          },
          {
            'visit': {
              'stopLocationIds': ['W']
            }
          },
        ]);
      });

      test('leave the number of via locations to the server', () async {
        final (result, mock) = await planVia(
            List.generate(5, (i) => ViaLocation.passThrough(['S$i'])));
        expect(result, isA<Success<Route>>());
        expect(bodyOf(mock.requests.single)['via'] as List, hasLength(5));
      });
    });

    test('a different contract major declared by the gateway is ignored',
        () async {
      final (client, _) =
          makeClient((_) => resp(planBody, contractVersion: '4.0'));
      final result = await client.routing.plan(const PlanOptions(
          origin: Location.stop('A'), destination: Location.stop('B')));
      expect(result, isA<Success<Route>>());
    });

    test('a routing 400 is a badRequest naming the field its message names',
        () async {
      final (client, _) = makeClient((_) =>
          resp('{"message":"searchWindow is out of range"}', status: 400));
      final result = await client.routing.plan(stopsAB);
      final error = (result as Failure<Route>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.httpStatus, 400);
      expect(error.field, 'searchWindow');
    });

    test('a 400 names a field only in the fixed message shapes', () async {
      for (final (message, field) in [
        ('limit is out of range', 'limit'),
        ('limit is required', 'limit'),
        ('limit is not allowed', 'limit'),
        ('body is invalid', 'body'),
        (
          'preferences.street.walk.speed is out of range',
          'preferences.street.walk.speed'
        ),
        ('via.visit.coordinate is not allowed', 'via.visit.coordinate'),
        ('.limit is invalid', null),
        ('limit must be an integer', null),
        ('limit is out of range: 0', null),
        ('missing or unreadable body', null),
      ]) {
        final (client, _) = makeClient((_) => resp(
            jsonEncode({'error': 'bad_request', 'message': message}),
            status: 400));
        final result = await client.stops.search(const StopFilter(name: 'M'));
        final error = (result as Failure<List<Stop>>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: message);
        expect(error.field, field, reason: message);
      }
    });

    test('any other 403 keeps the gateway message', () async {
      final (client, _) = makeClient((_) => resp(
          '{"error":"Access to this API has been disallowed"}',
          status: 403));
      final result = await client.routing.departures('S');
      final error = (result as Failure<List<Departure>>).error;
      expect(error.code, SpiderErrorCode.unauthorized);
      expect(error.serverCode, isNull);
    });

    test(
        'departures keeps every row the router returns and carries the '
        'service date', () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {
          'realtimeDeparture': 36060,
          'realtime': true,
          'realtimeState': 'UPDATED',
        }),
        stoptimeJson('1:T2', {
          'scheduledDeparture': 88800,
          'realtimeDeparture': 88800,
          'headsign': 'main square',
          'trip': {
            'gtfsId': '1:T2',
            'bikesAllowed': 'NO_INFORMATION',
            'wheelchairAccessible': 'NO_INFORMATION',
            'route': routeJson('1:R5', {'shortName': '5', 'mode': 'TRAM'}),
          },
        }),
      ], {
        'name': 'Main Square',
        'wheelchairBoarding': 'POSSIBLE'
      });
      final (client, mock) = makeClient((_) => resp(body));
      final result =
          await client.routing.departures('S', numberOfDepartures: 10);
      final departures = (result as Success<List<Departure>>).value;
      expect(bodyOf(mock.requests.single)['numberOfDepartures'], 10);
      expect(departures.length, 2);
      expect(departures[0].scheduledTimeEpochMs, (1784066400 + 36000) * 1000);
      expect(departures[0].mode, TransitMode.bus);
      expect(departures[0].realtimeState, RealtimeState.updated);
      expect(departures[0].isRealtime, true);
      expect(departures[0].serviceDate, '2026-07-15');
      // A row whose headsign is the stop's own name is a real departure, not a terminating trip.
      expect(departures[1].headsign, 'main square');
      // 24:40 on the 15th's timetable runs on the 16th's clock but keeps the wire's service date, the 15th.
      expect(departures[1].serviceDate, '2026-07-15');
    });

    test('departures maps the route, stop and accessibility display fields',
        () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {
          'stop': {'gtfsId': '1:ST-P2', 'platformCode': '2'},
          'trip': {
            'gtfsId': '1:T1',
            'bikesAllowed': 'NO_INFORMATION',
            'wheelchairAccessible': 'NOT_POSSIBLE',
            'route': routeJson('1:R12', {'mode': 'BUS'}),
          },
        }),
        stoptimeJson('1:T2', {
          'scheduledDeparture': 36600,
          'stop': {'gtfsId': '1:ST-P1', 'platformCode': null},
          'trip': {
            'gtfsId': '1:T2',
            'bikesAllowed': 'NO_INFORMATION',
            'wheelchairAccessible': 'NO_INFORMATION',
            'route': routeJson('1:R5', {
              'shortName': null,
              'longName': null,
              'color': null,
              'textColor': null,
              'mode': 'BUS'
            }),
          },
        }),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.routing.departures('1:ST');
      final departures = (result as Success<List<Departure>>).value;
      final full = departures[0];
      expect(full.routeGtfsId, '1:R12');
      expect(full.routeColor, 'FF0000');
      expect(full.routeTextColor, 'FFFFFF');
      expect(full.stopGtfsId, '1:ST-P2');
      expect(full.platformCode, '2');
      expect(full.wheelchairAccessible, WheelchairBoarding.notPossible);
      final bare = departures[1];
      expect(bare.routeGtfsId, '1:R5');
      expect(bare.routeColor, isNull);
      expect(bare.routeTextColor, isNull);
      expect(bare.stopGtfsId, '1:ST-P1');
      expect(bare.platformCode, isNull);
      expect(bare.wheelchairAccessible, isNull);
    });

    test(
        'departures maps the typical delays and level times, null when unknown',
        () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {
          'typicalArrivalDelay': 45,
          'typicalDepartureDelay': -30,
          'levelArrival': 36045,
          'levelDeparture': 35970,
        }),
        stoptimeJson('1:T2', {
          'typicalArrivalDelay': null,
          'typicalDepartureDelay': null,
        }),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final departures =
          ((await client.routing.departures('S')) as Success<List<Departure>>)
              .value;
      expect(departures.map((d) => d.typicalArrivalDelay).toList(),
          [const Duration(seconds: 45), null]);
      expect(departures.map((d) => d.typicalDepartureDelay).toList(),
          [const Duration(seconds: -30), null]);
      expect(departures.map((d) => d.levelArrivalEpochMs).toList(),
          [(1784066400 + 36045) * 1000, null]);
      expect(departures.map((d) => d.levelDepartureEpochMs).toList(),
          [(1784066400 + 35970) * 1000, null]);

      final (stationClient, _) =
          makeClient((_) => resp(departuresJson([stoptimeJson('1:T1')])));
      final fromStation = ((await stationClient.routing.departures('1:ST'))
              as Success<List<Departure>>)
          .value;
      expect(fromStation.single.typicalArrivalDelay, Duration.zero);
    });

    test('departures maps the stop position, null when absent', () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {'stopPosition': 7}),
        stoptimeJson('1:T2'),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final departures =
          ((await client.routing.departures('S')) as Success<List<Departure>>)
              .value;
      expect(departures.map((d) => d.stopPosition).toList(), [7, null]);
    });

    test('departures maps the pickup and dropoff types', () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {
          'pickupType': 'COORDINATE_WITH_DRIVER',
          'dropoffType': 'NONE',
        }),
        stoptimeJson('1:T2'),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final departures =
          ((await client.routing.departures('S')) as Success<List<Departure>>)
              .value;
      expect(departures.map((d) => (d.pickupType, d.dropoffType)).toList(), [
        (PickupDropoffType.coordinateWithDriver, PickupDropoffType.none),
        (PickupDropoffType.scheduled, PickupDropoffType.scheduled),
      ]);
    });

    test(
        'departures posts the default count and a 24 h time range to '
        '/routing/v1/departures', () async {
      final (client, mock) = makeClient((_) => resp(departuresJson(const [])));
      await client.routing.departures('S');
      final req = mock.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.path, '/routing/v1/departures');
      expect(req.headers['content-type'], 'application/json');
      expect(bodyOf(req),
          {'id': 'S', 'numberOfDepartures': 30, 'timeRange': 86400});
    });

    test('departures sends excludeModes only when a real mode is excluded',
        () async {
      final (client, mock) = makeClient((_) => resp(departuresJson(const [])));
      await client.routing.departures('S');
      await client.routing.departures('S',
          excludedModes: const [TransitMode.walk, TransitMode.unknown]);
      await client.routing.departures('S', excludedModes: const [
        TransitMode.bus,
        TransitMode.walk,
        TransitMode.trolleybus
      ]);
      expect(bodyOf(mock.requests[0]).containsKey('excludeModes'), isFalse);
      expect(bodyOf(mock.requests[1]).containsKey('excludeModes'), isFalse);
      expect(bodyOf(mock.requests[2]), {
        'id': 'S',
        'numberOfDepartures': 30,
        'timeRange': 86400,
        'excludeModes': ['BUS', 'TROLLEYBUS'],
      });
    });

    test('departures sends reliability only when set', () async {
      final (client, mock) = makeClient((_) => resp(departuresJson(const [])));
      await client.routing.departures('S');
      await client.routing.departures('S', reliability: Reliability.verySafe);
      expect(bodyOf(mock.requests[0]).containsKey('reliability'), isFalse);
      expect(bodyOf(mock.requests[1])['reliability'], 'VERY_SAFE');
    });

    test('departures reads the service date from the wire', () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {'serviceDate': '2026-07-14'}),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final departures =
          ((await client.routing.departures('S')) as Success<List<Departure>>)
              .value;
      expect(departures.single.serviceDate, '2026-07-14');
    });

    test('departures sends the start time in Unix seconds', () async {
      final (client, mock) = makeClient((_) => resp(departuresJson(const [])));
      await client.routing.departures('S',
          startTime:
              DateTime.fromMillisecondsSinceEpoch(1791612000999, isUtc: true));
      expect(bodyOf(mock.requests.single)['startTime'], 1791612000);
    });

    test('departures for an unknown id (stop null) is notFound', () async {
      final (client, _) = makeClient((_) => resp('{"stop":null}'));
      final result = await client.routing.departures('1:NOPE');
      final error = (result as Failure<List<Departure>>).error;
      expect(error.code, SpiderErrorCode.notFound);
      expect(error.message, contains('1:NOPE'));
    });

    test('departures rejects a time range outside (0, 24 h] without a request',
        () async {
      for (final range in [0, -60, 86401]) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final result =
            await client.routing.departures('S', timeRangeSeconds: range);
        final error = (result as Failure<List<Departure>>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: '$range');
        expect(error.field, 'timeRange');
        expect(error.message, 'timeRange is out of range');
        expect(mock.requests, isEmpty);
      }
      final (client, mock) = makeClient((_) => resp(departuresJson(const [])));
      await client.routing.departures('S', timeRangeSeconds: 1);
      expect(bodyOf(mock.requests.single)['timeRange'], 1);
    });

    test('trip posts the service date, and reliability only when set',
        () async {
      final (client, mock) = makeClient((_) => resp(tripJson(const [])));
      final result = await client.routing.trip('T1', '2026-08-21');
      expect(result, isA<Success<TripDetails>>());
      final req = mock.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.path, '/routing/v1/trip');
      expect(bodyOf(req), {'id': 'T1', 'serviceDate': '2026-08-21'});

      await client.routing
          .trip('T1', '2026-08-21', reliability: Reliability.safe);
      expect(bodyOf(mock.requests[1]),
          {'id': 'T1', 'serviceDate': '2026-08-21', 'reliability': 'SAFE'});
    });

    test('trip posts the run start time only when set', () async {
      final (client, mock) = makeClient((_) => resp(tripJson(const [])));
      await client.routing.trip('T1', '2026-08-21', startTime: '8:10:00');
      await client.routing.trip('T1', '2026-08-21', startTime: '');
      expect(mock.requests.map(bodyOf), [
        {'id': 'T1', 'serviceDate': '2026-08-21', 'startTime': '8:10:00'},
        {'id': 'T1', 'serviceDate': '2026-08-21'},
      ]);
    });

    test('trip carries the requested service date', () async {
      final (client, _) = makeClient((_) => resp(tripJson(const [])));
      final trip = ((await client.routing.trip('T1', '2026-08-20'))
              as Success<TripDetails>)
          .value;
      expect(trip.serviceDate, '2026-08-20');
    });

    test('trip for an unknown id (trip null) is notFound', () async {
      final (client, _) = makeClient((_) => resp('{"trip":null}'));
      final result = await client.routing.trip('1:NOPE', '2026-08-21');
      final error = (result as Failure<TripDetails>).error;
      expect(error.code, SpiderErrorCode.notFound);
      expect(error.message, contains('1:NOPE'));
    });

    test('trip maps stops, geometry and enums', () async {
      final body = tripJson([
        tripStoptimeJson('1:S1', {
          'scheduledDeparture': 36030,
          'realtimeArrival': 36050,
          'realtimeDeparture': 36080,
          'realtime': true,
        }, {
          'wheelchairBoarding': 'POSSIBLE'
        })
      ], {
        'bikesAllowed': 'NOT_ALLOWED',
        'tripGeometry': {'points': '_izlhA~rlgdF', 'length': 2},
      });
      final (client, mock) = makeClient((_) => resp(body));
      final result = await client.routing.trip('T1', '2026-08-21');
      final trip = (result as Success<TripDetails>).value;
      expect(trip.mode, TransitMode.bus);
      expect(trip.bikesAllowed, BikesAllowed.notAllowed);
      expect(trip.serviceDate, '2026-08-21');
      expect(trip.stops.length, 1);
      expect(
          trip.stops[0].scheduledArrivalEpochMs, (1787263200 + 36000) * 1000);
      expect(trip.geometry.length, 1);
      expect(bodyOf(mock.requests.single),
          {'id': 'T1', 'serviceDate': '2026-08-21'});
    });

    test('trip maps the route, accessibility and stop display fields',
        () async {
      final body = tripJson([
        tripStoptimeJson(
            '1:S1', const {}, {'platformCode': '3', 'zoneId': 'P'}),
        tripStoptimeJson('1:S2', {'scheduledArrival': 36600},
            {'name': 'B', 'platformCode': null, 'zoneId': null}),
      ], {
        'wheelchairAccessible': 'POSSIBLE',
        'route': routeJson('1:R12', {
          'color': '00A0E2',
          'textColor': '000000',
          'mode': 'BUS',
        }),
      });
      final (client, _) = makeClient((_) => resp(body));
      final trip = ((await client.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      expect(trip.routeGtfsId, '1:R12');
      expect(trip.routeColor, '00A0E2');
      expect(trip.routeTextColor, '000000');
      expect(trip.wheelchairAccessible, WheelchairBoarding.possible);
      expect(trip.stops[0].platformCode, '3');
      expect(trip.stops[0].zoneId, 'P');
      expect(trip.stops[1].platformCode, isNull);
      expect(trip.stops[1].zoneId, isNull);

      final (bareClient, _) = makeClient((_) => resp(tripJson(const [], {
            'route': routeJson('1:R12', {
              'shortName': null,
              'longName': null,
              'color': null,
              'textColor': null,
              'mode': 'BUS',
            })
          })));
      final bare = ((await bareClient.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      expect(bare.routeColor, isNull);
      expect(bare.routeTextColor, isNull);
      expect(bare.wheelchairAccessible, isNull);
    });

    test(
        'trip maps the typical delays and level times per stop, null when unknown',
        () async {
      final body = tripJson([
        tripStoptimeJson('1:S1', {
          'typicalArrivalDelay': 30,
          'typicalDepartureDelay': -15,
          'levelArrival': 36030,
          'levelDeparture': 35985,
        }),
        tripStoptimeJson('1:S2', {
          'scheduledArrival': 36600,
          'typicalArrivalDelay': null,
          'typicalDepartureDelay': null,
        }),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final trip = ((await client.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      expect(trip.stops.map((s) => s.typicalArrivalDelay).toList(),
          [const Duration(seconds: 30), null]);
      expect(trip.stops.map((s) => s.typicalDepartureDelay).toList(),
          [const Duration(seconds: -15), null]);
      expect(trip.stops.map((s) => s.levelArrivalEpochMs).toList(),
          [(1787263200 + 36030) * 1000, null]);
      expect(trip.stops.map((s) => s.levelDepartureEpochMs).toList(),
          [(1787263200 + 35985) * 1000, null]);
    });

    test('trip maps the stop position and the geometry index per stop',
        () async {
      final body = tripJson([
        tripStoptimeJson('1:S1', {'stopPosition': 3, 'geometryIndex': 2}),
        tripStoptimeJson(
            '1:S2', {'scheduledArrival': 36600, 'stopPosition': 5}),
      ], {
        'tripGeometry': {
          'points': '_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI',
          'length': 3
        },
      });
      final (client, _) = makeClient((_) => resp(body));
      final trip = ((await client.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      final [first, second] = trip.stops;
      expect((first.stopPosition, second.stopPosition), (3, 5));
      final point = trip.geometry[first.geometryIndex!];
      expect(point.lat, closeTo(43.252, 1e-5));
      expect(point.lon, closeTo(-126.453, 1e-5));
      expect(second.geometryIndex, isNull);
    });

    test('trip maps the pickup and dropoff types, null on a canceled stop',
        () async {
      final body = tripJson([
        tripStoptimeJson('1:S1', {
          'pickupType': 'COORDINATE_WITH_DRIVER',
          'dropoffType': 'COORDINATE_WITH_DRIVER',
        }),
        tripStoptimeJson('1:S2', {
          'scheduledArrival': 36600,
          'realtimeState': 'CANCELED',
          'pickupType': null,
          'dropoffType': null,
        }),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final trip = ((await client.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      final [first, second] = trip.stops;
      expect((
        first.pickupType,
        first.dropoffType
      ), (
        PickupDropoffType.coordinateWithDriver,
        PickupDropoffType.coordinateWithDriver
      ));
      expect((second.pickupType, second.dropoffType), (null, null));
    });

    test('trip rejects a malformed service date without a request', () async {
      for (final date in ['', '20260821', '2026-02-30', '2026-8-21', 'today']) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final result = await client.routing.trip('T1', date);
        final error = (result as Failure<TripDetails>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: date);
        expect(error.field, 'serviceDate');
        expect(error.message, 'serviceDate is invalid');
        expect(mock.requests, isEmpty);
      }
    });

    String estimatedDelaysJson(List<Json>? entries) =>
        jsonEncode({'estimatedDelays': entries});

    test('estimatedDelays GETs the trip run and stop position', () async {
      final (client, mock) = makeClient((_) => resp(estimatedDelaysJson([
            {
              'reliability': 'STANDARD',
              'arrivalDelay': 30,
              'departureDelay': 0
            },
            {'reliability': 'SAFE', 'arrivalDelay': 60, 'departureDelay': -30},
            {
              'reliability': 'VERY_SAFE',
              'arrivalDelay': 120,
              'departureDelay': null
            },
          ])));
      final result =
          await client.routing.estimatedDelays('1:T1', '2026-08-21', 4);
      final delays = (result as Success<EstimatedDelays?>).value!;
      expect(
          [delays.standard, delays.safe, delays.verySafe]
              .map((l) => (l.arrivalDelay, l.departureDelay))
              .toList(),
          [
            (const Duration(seconds: 30), Duration.zero),
            (const Duration(minutes: 1), const Duration(seconds: -30)),
            (const Duration(minutes: 2), null),
          ]);
      final req = mock.requests.single;
      expect(req.method, 'GET');
      expect(req.body, isNull);
      expect(req.uri.path, '/routing/v1/estimated-delays');
      expect(req.uri.queryParameters,
          {'tripId': '1:T1', 'serviceDate': '2026-08-21', 'stopPosition': '4'});
      expect(req.headers['apikey'], 'secret-key');
      expect(req.headers['x-spider-contract-version'], contractVersion);
    });

    test('estimatedDelays sends the run start time only when set', () async {
      final (client, mock) =
          makeClient((_) => resp(jsonEncode({'estimatedDelays': null})));
      await client.routing
          .estimatedDelays('1:T1', '2026-08-21', 4, startTime: '25:10:00');
      await client.routing
          .estimatedDelays('1:T1', '2026-08-21', 4, startTime: '');
      expect(mock.requests.map((r) => r.uri.queryParameters), [
        {
          'tripId': '1:T1',
          'serviceDate': '2026-08-21',
          'stopPosition': '4',
          'startTime': '25:10:00',
        },
        {'tripId': '1:T1', 'serviceDate': '2026-08-21', 'stopPosition': '4'},
      ]);
    });

    test('estimatedDelays maps entries by level, not position', () async {
      final (client, _) = makeClient((_) => resp(estimatedDelaysJson([
            {'reliability': 'VERY_SAFE', 'arrivalDelay': 90},
            {'reliability': 'STANDARD', 'arrivalDelay': 0},
            {'reliability': 'SAFE', 'arrivalDelay': 45, 'departureDelay': -20},
          ])));
      final delays =
          ((await client.routing.estimatedDelays('1:T1', '2026-08-21', 0))
                  as Success<EstimatedDelays?>)
              .value!;
      expect(delays.standard.arrivalDelay, Duration.zero);
      expect(delays.safe.arrivalDelay, const Duration(seconds: 45));
      expect(delays.safe.departureDelay, const Duration(seconds: -20));
      expect(delays.verySafe.arrivalDelay, const Duration(seconds: 90));
      expect(delays.verySafe.departureDelay, isNull);
    });

    test('estimatedDelays null is a success', () async {
      final (client, _) = makeClient((_) => resp(estimatedDelaysJson(null)));
      final result =
          await client.routing.estimatedDelays('1:NOPE', '2026-08-21', 0);
      expect((result as Success<EstimatedDelays?>).value, isNull);
    });

    test(
        'estimatedDelays with a level missing or unknown is a decoding failure',
        () async {
      for (final entries in [
        [
          {'reliability': 'STANDARD', 'arrivalDelay': 30},
          {'reliability': 'SAFE', 'arrivalDelay': 60},
        ],
        [
          {'reliability': 'STANDARD', 'arrivalDelay': 30},
          {'reliability': 'SAFE', 'arrivalDelay': 60},
          {'reliability': 'EXTREME', 'arrivalDelay': 120},
        ],
        [
          {'reliability': 'STANDARD', 'arrivalDelay': '30'},
        ],
        [
          {'reliability': 'STANDARD', 'delay': 30},
        ],
      ]) {
        final (client, _) =
            makeClient((_) => resp(estimatedDelaysJson(entries)));
        final result =
            await client.routing.estimatedDelays('1:T1', '2026-08-21', 0);
        expect((result as Failure<EstimatedDelays?>).error.code,
            SpiderErrorCode.decoding,
            reason: '$entries');
      }
    });

    test('estimatedDelays rejects a malformed service date without a request',
        () async {
      for (final date in ['', '20260821', '2026-02-30']) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final result = await client.routing.estimatedDelays('1:T1', date, 0);
        final error = (result as Failure<EstimatedDelays?>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: date);
        expect(error.field, 'serviceDate');
        expect(mock.requests, isEmpty);
      }
    });

    test('an estimatedDelays 400 is a badRequest naming the field', () async {
      final (client, _) = makeClient((_) => resp(
          jsonEncode({
            'code': 'bad_request',
            'message': 'stopPosition is invalid',
            'field': 'stopPosition'
          }),
          status: 400));
      final result =
          await client.routing.estimatedDelays('1:T1', '2026-08-21', -1);
      final error = (result as Failure<EstimatedDelays?>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.field, 'stopPosition');
    });
  });

  group('stops', () {
    test('search builds the filter expression with escaping and maps hits',
        () async {
      const body =
          '{"hits":[{"gtfsId":"S1","name":"Main","lat":49.1,"lon":16.6,"country":"CZ","city":"Example City"}],"query":"Main"}';
      final (client, mock) = makeClient((_) => resp(body));
      final result = await client.stops
          .search(const StopFilter(name: 'Main', country: 'CZ', city: 'Br"no'));
      final stops = (result as Success<List<Stop>>).value;
      expect(stops.length, 1);
      expect(stops[0].city, 'Example City');
      expect(mock.requests[0].method, 'POST');
      expect(mock.requests[0].uri.path, '/stops/v1/search');
      final body2 = bodyOf(mock.requests[0]);
      expect(body2['q'], 'Main');
      expect(body2['filter'], r'country = "CZ" AND city = "Br\"no"');
    });

    test('search maps code and wheelchair boarding', () async {
      const body = '{"hits":['
          '{"gtfsId":"1:U1","name":"Station","code":"ZV","wheelchairBoarding":1,"lat":49.19,"lon":16.6},'
          '{"gtfsId":"1:U2","name":"Stop","wheelchairBoarding":2,"lat":49.2,"lon":16.61},'
          '{"gtfsId":"1:U3","name":"Bare","wheelchairBoarding":0,"lat":49.21,"lon":16.62},'
          '{"gtfsId":"1:U4","name":"Odd","wheelchairBoarding":7,"lat":49.22,"lon":16.63}'
          ']}';
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.stops.search(const StopFilter(name: 'S'));
      final stops = (result as Success<List<Stop>>).value;
      expect(stops[0].lat, 49.19);
      expect(stops[0].lon, 16.6);
      expect(stops[0].code, 'ZV');
      expect(stops[0].wheelchairBoarding, WheelchairBoarding.possible);
      expect(stops[1].code, isNull);
      expect(stops[1].wheelchairBoarding, WheelchairBoarding.notPossible);
      expect(stops[2].wheelchairBoarding, isNull);
      expect(stops[3].wheelchairBoarding, WheelchairBoarding.unknown);
    });

    test('search with only a name omits the filter and sends limit 20',
        () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.search(const StopFilter(name: 'Main'));
      final body = bodyOf(mock.requests[0]);
      expect(body['q'], 'Main');
      expect(body.containsKey('filter'), false);
      expect(body['limit'], 20);
    });

    test('search maps modes, an unknown mode to unknown, absent to empty',
        () async {
      const body = '{"hits":['
          '{"gtfsId":"1:U1","name":"Hub","modes":["BUS","RAIL","HOVERCRAFT"],"lat":49.19,"lon":16.6},'
          '{"gtfsId":"1:U2","name":"Unserved","lat":49.2,"lon":16.61}'
          ']}';
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.stops.search(const StopFilter(name: 'H'));
      final stops = (result as Success<List<Stop>>).value;
      expect(stops[0].modes,
          [TransitMode.bus, TransitMode.rail, TransitMode.unknown]);
      expect(stops[1].modes, isEmpty);
    });

    test('a modes filter matches stops served by any of the modes', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.search(const StopFilter(
          city: 'Example City', modes: [TransitMode.rail, TransitMode.tram]));
      expect(bodyOf(mock.requests.single)['filter'],
          'city = "Example City" AND modes IN ["RAIL", "TRAM"]');
    });

    test('a modes filter ignores unknown', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.search(const StopFilter(
          name: 'M', modes: [TransitMode.unknown, TransitMode.rail]));
      await client.stops
          .search(const StopFilter(name: 'M', modes: [TransitMode.unknown]));
      expect(bodyOf(mock.requests[0])['filter'], 'modes IN ["RAIL"]');
      expect(bodyOf(mock.requests[1]).containsKey('filter'), false);
    });

    test('search rejects a limit outside 1–50 without a request', () async {
      for (final limit in [0, 51]) {
        final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
        final result =
            await client.stops.search(StopFilter(name: 'Main', limit: limit));
        final error = (result as Failure<List<Stop>>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: '$limit');
        expect(error.field, 'limit');
        expect(error.message, 'limit is out of range');
        expect(mock.requests, isEmpty);
      }
      for (final limit in [1, 50]) {
        final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
        await client.stops.search(StopFilter(name: 'Main', limit: limit));
        expect(bodyOf(mock.requests.single)['limit'], limit);
      }
    });

    test('a gateway 400 is a badRequest naming the field', () async {
      final (client, _) = makeClient((_) => resp(
          '{"error":"bad_request","message":"limit is out of range"}',
          status: 400));
      final result = await client.stops.search(const StopFilter(name: 'M'));
      final error = (result as Failure<List<Stop>>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.httpStatus, 400);
      expect(error.field, 'limit');
    });

    test('a search-index 400 is a badRequest without a field', () async {
      final (client, _) = makeClient((_) => resp(
          '{"message":"Attribute `name` is not filterable.","code":"invalid_search_filter","type":"invalid_request"}',
          status: 400));
      final result = await client.stops.search(const StopFilter(name: 'M'));
      final error = (result as Failure<List<Stop>>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.serverCode, 'invalid_search_filter');
      expect(error.field, isNull);
    });

    test('admin-level (city) filter uses bare attribute names', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.search(const StopFilter(city: 'Example City'));
      final body = bodyOf(mock.requests[0]);
      expect(body['q'], '');
      expect(body['filter'], 'city = "Example City"');
    });

    test('near composes a geoRadius filter, geoPoint sort, and empty query',
        () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.near(49.19, 16.61, radiusMeters: 500, limit: 10);
      final body = bodyOf(mock.requests[0]);
      expect(body['q'], '');
      expect(body['filter'], '_geoRadius(49.19, 16.61, 500)');
      expect(body['sort'], ['_geoPoint(49.19, 16.61):asc']);
      expect(body['limit'], 10);
    });

    test('near without a radius sorts by distance but adds no filter',
        () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.near(49.19, 16.61);
      final body = bodyOf(mock.requests[0]);
      expect(body.containsKey('filter'), false);
      expect(body['sort'], ['_geoPoint(49.19, 16.61):asc']);
      expect(body['limit'], 20);
    });

    test('within composes a geoBoundingBox filter (max corner, then min)',
        () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await client.stops.within(49.18, 16.59, 49.21, 16.63);
      final body = bodyOf(mock.requests[0]);
      expect(body['filter'], '_geoBoundingBox([49.21, 16.63], [49.18, 16.59])');
      expect(body.containsKey('sort'), false);
      expect(body['limit'], 20);
    });

    test('byId filters on gtfsId, caps to 1, and maps the first hit', () async {
      const body =
          '{"hits":[{"gtfsId":"1:39822","name":"Hlavní nádraží","lat":49.19,"lon":16.61,"city":"Example City"}],"query":""}';
      final (client, mock) = makeClient((_) => resp(body));
      final result = await client.stops.byId('1:39822');
      final stop = (result as Success<Stop?>).value;
      expect(stop, isNotNull);
      expect(stop!.name, 'Hlavní nádraží');
      final sent = bodyOf(mock.requests[0]);
      expect(sent['q'], '');
      expect(sent['filter'], 'gtfsId = "1:39822"');
      expect(sent['limit'], 1);
    });

    test('byId returns null when there are no hits', () async {
      final (client, _) = makeClient((_) => resp('{"hits":[]}'));
      final result = await client.stops.byId('nope');
      expect((result as Success<Stop?>).value, isNull);
    });

    test('radiusMeters without near throws before any request', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[]}'));
      await expectLater(
        client.stops.search(const StopFilter(radiusMeters: 500)),
        throwsA(isA<ArgumentError>()),
      );
      expect(mock.requests, isEmpty);
    });
  });

  group('places', () {
    test('search GETs q and the default limit, without a location', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[],"query":"q"}'));
      final result = await client.places.search('Hlavní nádraží');
      expect((result as Success<List<PlaceHit>>).value, isEmpty);
      final req = mock.requests.single;
      expect(req.method, 'GET');
      expect(req.uri.path, '/places/v1/search');
      expect(req.uri.queryParameters, {'q': 'Hlavní nádraží', 'limit': '10'});
      expect(req.body, isNull);
      expect(req.headers['apikey'], 'secret-key');
      expect(req.headers['x-spider-contract-version'], contractVersion);
    });

    test('search sends a location as latitude and longitude', () async {
      final (client, mock) = makeClient((_) => resp('{"hits":[],"query":"q"}'));
      await client.places
          .search('Údolní 53', near: const GeoPoint(49.19, 16.6), limit: 5);
      final uri = mock.requests.single.uri;
      expect(uri.queryParameters, {
        'q': 'Údolní 53',
        'limit': '5',
        'latitude': '49.19',
        'longitude': '16.6',
      });
      expect(uri.query, contains('q=%C3%9Adoln%C3%AD+53'));
    });

    test('search maps hits, labels, category and distance', () async {
      const body = '{"hits":['
          '{"id":"1:U1234Z1","type":"stop","gtfsId":"1:U1234Z1","name":"Hlavní nádraží","code":"1",'
          '"wheelchairBoarding":1,"modes":["TRAM","BUS"],"lat":49.190612,"lon":16.612951,"country":"Česko",'
          '"region":"Jihomoravský kraj","district":"okres Brno-město","city":"Brno",'
          '"suburb":"Brno-střed","distance":670},'
          '{"id":"ruian-19153635","type":"address","name":"Údolní 244/53","lat":49.198361,"lon":16.594827,'
          '"category":"building","city":"Brno"},'
          '{"id":"m","type":"place","name":"Brno","lat":49,"lon":16,"category":"municipality"},'
          '{"id":"osm-w29239083","type":"poi","name":"Vaňkovka","lat":49.18904,"lon":16.614627,"category":"mall"}'
          '],"query":"Brno"}';
      final (client, _) = makeClient((_) => resp(body));
      final hits =
          ((await client.places.search('Brno')) as Success<List<PlaceHit>>)
              .value;
      expect(hits.map((h) => h.type).toList(), [
        PlaceType.stop,
        PlaceType.address,
        PlaceType.place,
        PlaceType.poi,
      ]);
      final stop = hits[0];
      expect(stop.id, '1:U1234Z1');
      expect(stop.name, 'Hlavní nádraží');
      expect(stop.lat, 49.190612);
      expect(stop.lon, 16.612951);
      expect(stop.category, isNull);
      expect(stop.country, 'Česko');
      expect(stop.region, 'Jihomoravský kraj');
      expect(stop.district, 'okres Brno-město');
      expect(stop.city, 'Brno');
      expect(stop.suburb, 'Brno-střed');
      expect(stop.distance, 670);
      final asStop = stop.stop!;
      expect(asStop.gtfsId, '1:U1234Z1');
      expect(asStop.name, 'Hlavní nádraží');
      expect(asStop.code, '1');
      expect(asStop.wheelchairBoarding, WheelchairBoarding.possible);
      expect(asStop.modes, [TransitMode.tram, TransitMode.bus]);
      expect(asStop.lat, 49.190612);
      expect(asStop.lon, 16.612951);
      expect(asStop.city, 'Brno');
      expect(asStop.suburb, 'Brno-střed');
      expect(hits.skip(1).map((h) => h.stop), everyElement(isNull));
      final address = hits[1];
      expect(address.category, 'building');
      expect(address.city, 'Brno');
      expect(address.suburb, isNull);
      expect(address.distance, isNull);
      expect(hits[2].lat, 49.0);
      expect(hits[3].category, 'mall');
    });

    test('an unknown type is unknown and unknown keys are ignored', () async {
      const body =
          '{"hits":[{"id":"x","type":"ferry_terminal","name":"Přístaviště",'
          '"lat":49.23,"lon":16.52,"rank":3,"extra":{"a":1}}],"total":1,"query":"Přístaviště"}';
      final (client, _) = makeClient((_) => resp(body));
      final hits = ((await client.places.search('Přístaviště'))
              as Success<List<PlaceHit>>)
          .value;
      expect(hits.single.type, PlaceType.unknown);
      expect(hits.single.name, 'Přístaviště');
    });

    test('a street hit is unknown', () async {
      const body = '{"hits":[{"id":"s","type":"street","name":"Údolní",'
          '"lat":49.19,"lon":16.6,"category":"street"}],"query":"Údolní"}';
      final (client, _) = makeClient((_) => resp(body));
      final hits =
          ((await client.places.search('Údolní')) as Success<List<PlaceHit>>)
              .value;
      expect(hits.single.type, PlaceType.unknown);
      expect(hits.single.category, 'street');
    });

    test('search rejects a limit outside 1–20 without a request', () async {
      for (final limit in [0, 21]) {
        final (client, mock) =
            makeClient((_) => resp('{"hits":[],"query":"q"}'));
        final result = await client.places.search('Brno', limit: limit);
        final error = (result as Failure<List<PlaceHit>>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: '$limit');
        expect(error.field, 'limit');
        expect(error.message, 'limit is out of range');
        expect(mock.requests, isEmpty);
      }
      for (final limit in [1, 20]) {
        final (client, mock) =
            makeClient((_) => resp('{"hits":[],"query":"q"}'));
        await client.places.search('Brno', limit: limit);
        expect(mock.requests.single.uri.queryParameters['limit'], '$limit');
      }
    });

    test('a 400 envelope is a badRequest naming the field', () async {
      final (client, _) = makeClient((_) => resp(
          jsonEncode({
            'code': 'bad_request',
            'message': 'q is out of range',
            'field': 'q',
          }),
          status: 400));
      final result = await client.places.search('B');
      final error = (result as Failure<List<PlaceHit>>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.httpStatus, 400);
      expect(error.serverCode, 'bad_request');
      expect(error.field, 'q');
    });

    test('a 429 is rateLimited and a 401 unauthorized', () async {
      for (final (status, code, expected) in [
        (429, 'rate_limited', SpiderErrorCode.rateLimited),
        (401, 'key_invalid', SpiderErrorCode.unauthorized),
      ]) {
        final (client, _) = makeClient((_) =>
            resp(jsonEncode({'code': code, 'message': 'x'}), status: status));
        final error =
            ((await client.places.search('Brno')) as Failure<List<PlaceHit>>)
                .error;
        expect(error.code, expected, reason: code);
        expect(error.serverCode, code);
      }
    });

    test('a hit missing a required member is a decoding failure', () async {
      final (client, _) = makeClient(
          (_) => resp('{"hits":[{"id":"x","type":"stop","name":"A"}]}'));
      final error =
          ((await client.places.search('Brno')) as Failure<List<PlaceHit>>)
              .error;
      expect(error.code, SpiderErrorCode.decoding);
    });
  });

  group('realtime', () {
    test('vehicles maps and converts seconds to millis', () async {
      const body =
          '{"vehicles":[{"tripId":"1:T1","serviceDate":"2026-07-15","latitude":49.1,"longitude":16.6,"occupancyStatus":"FEW_SEATS_AVAILABLE","timestamp":1700000000}],"missing":["1:T9"],"feedTimestamp":1700000000,"staleSeconds":3}';
      final (client, mock) = makeClient((_) => resp(body));
      final result =
          await client.realtime.vehicles('2026-07-15', ['1:T1', '1:T9']);
      final positions = (result as Success<VehiclePositions>).value;
      expect(positions.vehicles[0].timestampEpochMs, 1700000000 * 1000);
      expect(
          positions.vehicles[0].occupancy, OccupancyStatus.fewSeatsAvailable);
      expect(positions.missing, ['1:T9']);
      expect(positions.freshness.staleSeconds, 3);
      expect(positions.freshness.feedTimestampEpochMs, 1700000000 * 1000);
      expect(positions.vehicles[0].serviceDate, '2026-07-15');
      expect(mock.requests[0].uri.queryParameters,
          {'serviceDate': '2026-07-15', 'tripIds': '1:T1,1:T9'});
    });

    test('each call targets its /v1 path', () async {
      final calls = <(String, String), Future<Object?> Function(SpiderClient)>{
        ('GET', '/realtime/v1/vehicles'): (c) =>
            c.realtime.vehicles('2026-07-15', ['1:T1']),
        ('GET', '/realtime/v1/vehicles/by-trip/1%3AT1'): (c) =>
            c.realtime.vehicleForTrip('1:T1', '2026-07-15'),
        ('GET', '/realtime/v1/trip-updates'): (c) =>
            c.realtime.tripUpdates('2026-07-15', ['1:T1']),
        ('GET', '/realtime/v1/delays'): (c) =>
            c.realtime.delays('2026-07-15', ['1:T1']),
        ('GET', '/realtime/v1/alerts'): (c) => c.realtime.alerts(),
      };
      for (final MapEntry(key: (method, path), value: call) in calls.entries) {
        final (client, mock) = makeClient((_) => resp('{}'));
        await call(client);
        final req = mock.requests.single;
        expect((req.method, req.uri.path), (method, path));
      }
    });

    test('vehicles keeps feed-prefixed ids as the service sends them',
        () async {
      const body =
          '{"vehicles":[{"tripId":"1:T1","serviceDate":"2026-07-14","routeId":"1:R1","vehicleId":"1:V7","stopId":"1:S1","latitude":49.19,"longitude":16.6}],"missing":[]}';
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.realtime.vehicles('2026-07-15', ['1:T1']);
      final vehicle = (result as Success<VehiclePositions>).value.vehicles[0];
      expect(vehicle.vehicleId, '1:V7');
      expect(vehicle.tripId, '1:T1');
      expect(vehicle.serviceDate, '2026-07-14');
      expect(vehicle.stopId, '1:S1');
      expect(vehicle.latitude, 49.19);
      expect(vehicle.longitude, 16.6);
    });

    test('vehicles maps the run start time, accessibility and features',
        () async {
      const body =
          '{"vehicles":[{"tripId":"1:T1","serviceDate":"2026-07-15","startTime":"25:10:00","latitude":49.1,"longitude":16.6,"wheelchairAccessible":"WHEELCHAIR_ACCESSIBLE","airConditioning":true,"wifi":false,"cardPayment":true},{"tripId":"1:T2","serviceDate":"2026-07-15","latitude":49.1,"longitude":16.6,"wheelchairAccessible":"WHEELCHAIR_INACCESSIBLE"},{"tripId":"1:T3","serviceDate":"2026-07-15","latitude":49.1,"longitude":16.6,"wheelchairAccessible":"UNKNOWN"},{"tripId":"1:T4","serviceDate":"2026-07-15","latitude":49.1,"longitude":16.6,"wheelchairAccessible":"SOMETHING_NEW"}],"missing":[]}';
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.realtime
          .vehicles('2026-07-15', ['1:T1', '1:T2', '1:T3', '1:T4']);
      final vehicles = (result as Success<VehiclePositions>).value.vehicles;
      final full = vehicles[0];
      expect(full.startTime, '25:10:00');
      expect(full.wheelchairAccessible, WheelchairBoarding.possible);
      expect((full.airConditioning, full.wifi, full.cardPayment),
          (true, false, true));
      expect(vehicles[1].wheelchairAccessible, WheelchairBoarding.notPossible);
      expect(vehicles[2].wheelchairAccessible, isNull);
      expect(vehicles[3].wheelchairAccessible, WheelchairBoarding.unknown);
      final bare = vehicles[1];
      expect(bare.startTime, isNull);
      expect((bare.airConditioning, bare.wifi, bare.cardPayment),
          (null, null, null));
    });

    test('vehicles with no trip ids is an empty success without a request',
        () async {
      final (client, mock) = makeClient((_) => resp('{}'));
      final result = await client.realtime.vehicles('2026-07-15', const []);
      final positions = (result as Success<VehiclePositions>).value;
      expect(positions.vehicles, isEmpty);
      expect(positions.missing, isEmpty);
      expect(positions.freshness.feedTimestampEpochMs, isNull);
      expect(mock.requests, isEmpty);
    });

    test('vehicles takes up to 50 trip ids and rejects more without a request',
        () async {
      final (client, mock) = makeClient((_) => resp('{}'));
      final result = await client.realtime
          .vehicles('2026-07-15', List.generate(51, (i) => '1:T$i'));
      final error = (result as Failure<VehiclePositions>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.field, 'tripIds');
      expect(error.message, 'tripIds is out of range');
      expect(mock.requests, isEmpty);
      final (okClient, okMock) = makeClient((_) => resp('{"vehicles":[]}'));
      await okClient.realtime
          .vehicles('2026-07-15', List.generate(50, (i) => '1:T$i'));
      expect(okMock.requests, hasLength(1));
    });

    test('a realtime 400 is a badRequest naming the field', () async {
      final (client, _) =
          makeClient((_) => resp('tripIds is out of range', status: 400));
      final result = await client.realtime.vehicles('2026-07-15', ['1:T1']);
      final error = (result as Failure<VehiclePositions>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.field, 'tripIds');
    });

    test('a vehicleForTrip 400 is a badRequest naming the field', () async {
      final (client, _) =
          makeClient((_) => resp('tripId is invalid', status: 400));
      final result = await client.realtime.vehicleForTrip('1:T1', '2026-07-15');
      final error = (result as Failure<LiveVehicleUpdate>).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.field, 'tripId');
    });

    test('vehicleForTrip GETs the trip run and decodes its service date',
        () async {
      const body =
          '{"vehicle":{"tripId":"1:T1","serviceDate":"2026-07-14","latitude":49.1,"longitude":16.6},"feedTimestamp":1700000000}';
      final (client, mock) = makeClient((_) => resp(body));
      final result = await client.realtime.vehicleForTrip('1:T1', '2026-07-14');
      final vehicle = (result as Success<LiveVehicleUpdate>).value.vehicle!;
      expect(vehicle.serviceDate, '2026-07-14');
      final req = mock.requests.single;
      expect(req.uri.path, '/realtime/v1/vehicles/by-trip/1%3AT1');
      expect(req.uri.queryParameters, {'serviceDate': '2026-07-14'});
    });

    test('vehicleForTrip and its poll send the run start time when set',
        () async {
      final (client, mock) = makeClient((_) => resp('{}'));
      await client.realtime
          .vehicleForTrip('1:T1', '2026-07-14', startTime: '8:10:00');
      await client.realtime
          .pollVehicleForTrip('1:T1', '2026-07-14', startTime: '08:20:00')
          .first;
      await client.realtime.vehicleForTrip('1:T1', '2026-07-14', startTime: '');
      await client.realtime
          .pollVehicleForTrip('1:T1', '2026-07-14', startTime: '')
          .first;
      expect(mock.requests.map((r) => r.uri.queryParameters), [
        {'serviceDate': '2026-07-14', 'startTime': '8:10:00'},
        {'serviceDate': '2026-07-14', 'startTime': '08:20:00'},
        {'serviceDate': '2026-07-14'},
        {'serviceDate': '2026-07-14'},
      ]);
    });

    test(
        'vehicles and vehicleForTrip reject a malformed service date without '
        'a request', () async {
      for (final date in ['', '20260715', '2026-02-30']) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final positions = await client.realtime.vehicles(date, ['1:T1']);
        final vehicle = await client.realtime.vehicleForTrip('1:T1', date);
        for (final error in [
          (positions as Failure<VehiclePositions>).error,
          (vehicle as Failure<LiveVehicleUpdate>).error,
        ]) {
          expect(error.code, SpiderErrorCode.badRequest, reason: date);
          expect(error.field, 'serviceDate');
        }
        expect(mock.requests, isEmpty);
      }
    });

    test('the vehicle polls send the service date', () async {
      final (client, mock) = makeClient((_) => resp('{}'));
      await client.realtime.pollVehicles('2026-07-15', ['1:T1']).first;
      await client.realtime.pollVehicleForTrip('1:T1', '2026-07-15').first;
      expect(mock.requests.map((r) => r.uri.queryParameters['serviceDate']),
          ['2026-07-15', '2026-07-15']);
    });

    test('vehicleForTrip 404 is a soft null', () async {
      final (client, _) = makeClient((_) => resp('{}', status: 404));
      final result = await client.realtime.vehicleForTrip('1:T1', '2026-07-15');
      expect((result as Success<LiveVehicleUpdate>).value.vehicle, isNull);
    });

    test('delays GETs one service date with the ids as sent', () async {
      const body =
          '{"serviceDate":"2026-07-15","delays":[{"tripId":"1:T1","routeId":"1:R1","delaySeconds":120,"scheduleRelationship":"SCHEDULED","stopTimeUpdates":[{"stopId":"1:S1","stopSequence":3,"arrivalDelay":120,"departureDelay":90}]}],"missing":["1:T2"],"feedTimestamp":1700000000,"staleSeconds":2}';
      final (client, mock) = makeClient((_) => resp(body));
      final result =
          await client.realtime.delays('2026-07-15', ['1:T2', '1:T1']);
      final delays = (result as Success<TripDelays>).value;

      final req = mock.requests.single;
      expect(req.method, 'GET');
      expect(req.uri.path, '/realtime/v1/delays');
      expect(req.uri.queryParameters,
          {'serviceDate': '2026-07-15', 'tripIds': '1:T1,1:T2'});

      expect(delays.serviceDate, '2026-07-15');
      final d = delays.delayFor('1:T1');
      expect(d?.routeId, '1:R1');
      expect(d?.delaySeconds, 120);
      expect(d?.stopTimeUpdates.first.stopId, '1:S1');
      expect(d?.stopTimeUpdates.first.arrivalDelay, 120);
      expect(delays.delayFor('T1'), isNull);
      expect(delays.missing, ['1:T2']);
      expect(delays.freshness.feedTimestampEpochMs, 1700000000 * 1000);
      expect(delays.freshness.staleSeconds, 2);
    });

    test('stop-time updates map their reliability levels by name', () async {
      final body = jsonEncode({
        'serviceDate': '2026-07-15',
        'tripUpdates': [
          {
            'tripId': '1:T1',
            'stopTimeUpdates': [
              {
                'stopId': '1:S1',
                'arrivalDelay': 60,
                'departureDelay': 30,
                'levelDelays': [
                  {
                    'reliability': 'STANDARD',
                    'arrivalDelay': 60,
                    'departureDelay': 30
                  },
                  {
                    'reliability': 'SAFE',
                    'arrivalDelay': 150,
                    'departureDelay': 0
                  },
                  {
                    'reliability': 'VERY_SAFE',
                    'arrivalDelay': 240,
                    'departureDelay': -45
                  },
                ],
              },
              {
                'stopId': '1:S2',
                'levelDelays': [
                  {'reliability': 'VERY_SAFE', 'departureDelay': -20},
                  {'reliability': 'SOMETHING_NEW', 'arrivalDelay': 999},
                  {'reliability': 'STANDARD', 'arrivalDelay': 90},
                ],
              },
              {'stopId': '1:S3', 'arrivalDelay': 60},
              {'stopId': '1:S4', 'levelDelays': []},
            ],
          },
        ],
        'missing': [],
      });
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.realtime.tripUpdates('2026-07-15', ['1:T1']);
      final stops = (result as Success<TripUpdates>)
          .value
          .tripUpdates
          .single
          .stopTimeUpdates;

      final full = stops[0].levelDelays!;
      expect(full.standard.arrivalDelay, 60);
      expect(full.standard.departureDelay, 30);
      expect(full.safe.arrivalDelay, 150);
      expect(full.safe.departureDelay, 0);
      expect(full.verySafe.arrivalDelay, 240);
      expect(full.verySafe.departureDelay, -45);

      final partial = stops[1].levelDelays!;
      expect(partial.standard.arrivalDelay, 90);
      expect(partial.standard.departureDelay, isNull);
      expect(partial.safe.arrivalDelay, isNull);
      expect(partial.safe.departureDelay, isNull);
      expect(partial.verySafe.arrivalDelay, isNull);
      expect(partial.verySafe.departureDelay, -20);

      expect(stops[2].levelDelays, isNull);
      expect(stops[3].levelDelays, isNull);
      expect(stops[0].toJson()['levelDelays'], {
        'standard': {'arrivalDelay': 60, 'departureDelay': 30},
        'safe': {'arrivalDelay': 150, 'departureDelay': 0},
        'verySafe': {'arrivalDelay': 240, 'departureDelay': -45},
      });
      expect(stops[2].toJson()['levelDelays'], isNull);
    });

    test('delays maps the stop-time updates\' reliability levels', () async {
      const body =
          '{"serviceDate":"2026-07-15","delays":[{"tripId":"1:T1","stopTimeUpdates":[{"stopId":"1:S1","arrivalDelay":60,"levelDelays":[{"reliability":"STANDARD","arrivalDelay":60},{"reliability":"SAFE","arrivalDelay":120},{"reliability":"VERY_SAFE","arrivalDelay":180}]}]}],"missing":[]}';
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.realtime.delays('2026-07-15', ['1:T1']);
      final levels = (result as Success<TripDelays>)
          .value
          .delayFor('1:T1')!
          .stopTimeUpdates
          .single
          .levelDelays!;
      expect(levels.safe.arrivalDelay, 120);
      expect(levels.verySafe.arrivalDelay, 180);
    });

    test('delays de-duplicates and sorts ids into one URL', () async {
      final urls = <String>[];
      for (final ids in [
        ['1:B', '1:A', '1:B'],
        ['1:A', '1:B'],
      ]) {
        final (client, mock) = makeClient((_) => resp(
            '{"serviceDate":"2026-07-15","delays":[],"missing":["1:A","1:B"]}'));
        final result = await client.realtime.delays('2026-07-15', ids);
        expect(result, isA<Success<TripDelays>>());
        urls.add(mock.requests.single.uri.toString());
      }
      expect(urls[0], urls[1]);
    });

    test('delays rejects fixed limits without a request', () async {
      final cases = <(String, List<String>, String, String)>[
        ('2026-07-15', const [], 'tripIds', 'tripIds is required'),
        ('2026-07-15', const ['1:T1', ' '], 'tripIds', 'tripIds is invalid'),
        ('2026-07-15', const ['1:T1', ''], 'tripIds', 'tripIds is invalid'),
        (
          '2026-07-15',
          List.generate(51, (i) => '1:T$i'),
          'tripIds',
          'tripIds is out of range'
        ),
        ('20260715', const ['1:T1'], 'serviceDate', 'serviceDate is invalid'),
      ];
      for (final (date, ids, field, message) in cases) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final result = await client.realtime.delays(date, ids);
        final error = (result as Failure<TripDelays>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: message);
        expect(error.field, field, reason: message);
        expect(error.message, message);
        expect(mock.requests, isEmpty, reason: message);
      }
    });

    test('tripUpdates GETs one service date and maps every run', () async {
      final body = jsonEncode({
        'serviceDate': '2026-07-15',
        'tripUpdates': [
          {
            'tripId': '1:T1',
            'startTime': '08:10:00',
            'routeId': '1:R1',
            'delaySeconds': 120,
            'scheduleRelationship': 'SCHEDULED',
            'stopTimeUpdates': [
              {'stopId': '1:S1', 'stopSequence': 3, 'arrivalDelay': 120}
            ],
          },
          {
            'tripId': '1:T1',
            'startTime': '08:20:00',
            'stopTimeUpdates': [],
            'modifications': [
              {
                'id': '1:M1',
                'startTimes': ['08:20:00'],
                'startStop': {'stopSequence': 4, 'stopId': '1:S4'},
                'endStop': {'stopSequence': 6},
                'replacementStops': [
                  {'stopId': '1:S9', 'travelTimeToStop': 180},
                  {
                    'stopId': '1:RT1',
                    'travelTimeToStop': 300,
                    'name': 'Detour stop',
                    'latitude': 49.2,
                    'longitude': 16.6
                  },
                ],
                'propagatedModificationDelay': 90,
                'alertId': '1:A1',
                'lastModifiedTime': 1700000000,
                'shape': '_p~iF~ps|U_ulLnnqC_mqNvxq`@',
              },
            ],
          },
        ],
        'missing': ['1:T2'],
        'feedTimestamp': 1700000000,
        'staleSeconds': 2,
      });
      final (client, mock) = makeClient((_) => resp(body));
      final result =
          await client.realtime.tripUpdates('2026-07-15', ['1:T2', '1:T1']);
      final updates = (result as Success<TripUpdates>).value;

      final req = mock.requests.single;
      expect(req.method, 'GET');
      expect(req.uri.path, '/realtime/v1/trip-updates');
      expect(req.uri.queryParameters,
          {'serviceDate': '2026-07-15', 'tripIds': '1:T1,1:T2'});

      expect(updates.serviceDate, '2026-07-15');
      expect(updates.missing, ['1:T2']);
      expect(updates.freshness.feedTimestampEpochMs, 1700000000 * 1000);
      expect(updates.freshness.staleSeconds, 2);
      final runs = updates.updatesFor('1:T1');
      expect(runs.map((u) => u.startTime), ['08:10:00', '08:20:00']);
      expect(updates.updatesFor('T1'), isEmpty);

      final live = runs[0];
      expect(live.routeId, '1:R1');
      expect(live.delaySeconds, 120);
      expect(live.scheduleRelationship, 'SCHEDULED');
      expect(live.stopTimeUpdates.single.stopId, '1:S1');
      expect(live.modifications, isEmpty);

      final detoured = runs[1];
      expect(detoured.stopTimeUpdates, isEmpty);
      expect(detoured.routeId, isNull);
      expect(detoured.delaySeconds, isNull);
      expect(detoured.scheduleRelationship, isNull);
      final m = detoured.modifications.single;
      expect(m.id, '1:M1');
      expect(m.startTimes, ['08:20:00']);
      expect((m.startStop?.stopSequence, m.startStop?.stopId), (4, '1:S4'));
      expect((m.endStop?.stopSequence, m.endStop?.stopId), (6, null));
      expect(m.replacementStops.map((s) => s.stopId), ['1:S9', '1:RT1']);
      expect(m.replacementStops[0].travelTimeToStopSeconds, 180);
      expect(m.replacementStops[0].name, isNull);
      expect(m.replacementStops[0].latitude, isNull);
      final realtimeStop = m.replacementStops[1];
      expect((realtimeStop.name, realtimeStop.latitude, realtimeStop.longitude),
          ('Detour stop', 49.2, 16.6));
      expect(m.propagatedModificationDelaySeconds, 90);
      expect(m.alertId, '1:A1');
      expect(m.lastModifiedEpochMs, 1700000000 * 1000);
      expect(m.shape, const [
        LatLon(38.5, -120.2),
        LatLon(40.7, -120.95),
        LatLon(43.252, -126.453),
      ]);
    });

    test('a tripUpdates modification without optional members', () async {
      final body = jsonEncode({
        'serviceDate': '2026-07-15',
        'tripUpdates': [
          {
            'tripId': '1:T1',
            'stopTimeUpdates': [],
            'modifications': [
              {
                'id': '1:M1',
                'replacementStops': [],
                'propagatedModificationDelay': 0
              },
            ],
          },
        ],
        'missing': [],
      });
      final (client, _) = makeClient((_) => resp(body));
      final result = await client.realtime.tripUpdates('2026-07-15', ['1:T1']);
      final update = (result as Success<TripUpdates>).value.tripUpdates.single;
      expect(update.startTime, isNull);
      final m = update.modifications.single;
      expect(m.startTimes, isNull);
      expect(m.startStop, isNull);
      expect(m.endStop, isNull);
      expect(m.replacementStops, isEmpty);
      expect(m.propagatedModificationDelaySeconds, 0);
      expect(m.alertId, isNull);
      expect(m.lastModifiedEpochMs, isNull);
      expect(m.shape, isNull);
    });

    test('tripUpdates rejects fixed limits without a request', () async {
      final cases = <(String, List<String>, String, String)>[
        ('2026-07-15', const [], 'tripIds', 'tripIds is required'),
        ('2026-07-15', const ['1:T1', ' '], 'tripIds', 'tripIds is invalid'),
        (
          '2026-07-15',
          List.generate(51, (i) => '1:T$i'),
          'tripIds',
          'tripIds is out of range'
        ),
        ('20260715', const ['1:T1'], 'serviceDate', 'serviceDate is invalid'),
      ];
      for (final (date, ids, field, message) in cases) {
        final (client, mock) = makeClient((_) => resp('{}'));
        final result = await client.realtime.tripUpdates(date, ids);
        final error = (result as Failure<TripUpdates>).error;
        expect(error.code, SpiderErrorCode.badRequest, reason: message);
        expect(error.field, field, reason: message);
        expect(error.message, message);
        expect(mock.requests, isEmpty, reason: message);
      }
    });

    test('pollTripUpdates sends the de-duplicated, sorted ids', () async {
      final (client, mock) = makeClient((_) => resp(
          '{"serviceDate":"2026-07-15","tripUpdates":[],"missing":["1:A","1:B"]}'));
      final first = await client.realtime
          .pollTripUpdates('2026-07-15', ['1:B', '1:A', '1:B']).first;
      expect(first, isA<Success<TripUpdates>>());
      expect(mock.requests.single.uri.queryParameters,
          {'serviceDate': '2026-07-15', 'tripIds': '1:A,1:B'});
    });

    test('delays counts distinct ids against the limit of 50', () async {
      final (client, mock) = makeClient(
          (_) => resp('{"serviceDate":"2026-07-15","delays":[],"missing":[]}'));
      final ids = [
        ...List.generate(50, (i) => '1:T$i'),
        ...List.generate(10, (i) => '1:T$i'),
      ];
      final result = await client.realtime.delays('2026-07-15', ids);
      expect(result, isA<Success<TripDelays>>());
      expect(mock.requests.single.uri.queryParameters['tripIds']!.split(','),
          hasLength(50));
    });
  });

  group('trip vehicle', () {
    const vehicleJson = {
      'id': '1:V7',
      'label': '7123',
      'wheelchairAccessible': 'POSSIBLE',
      'airConditioning': true,
      'wifi': false,
      'cardPayment': null,
    };

    void expectFullVehicle(TripVehicle? v) {
      expect(v, isNotNull);
      expect(v!.id, '1:V7');
      expect(v.label, '7123');
      expect(v.wheelchairAccessible, WheelchairBoarding.possible);
      expect(v.airConditioning, true);
      expect(v.wifi, false);
      expect(v.cardPayment, isNull);
    }

    test('a plan leg maps its vehicle, and a null vehicle is null', () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({'vehicle': vehicleJson}),
          legJson({'mode': 'WALK', 'route': null, 'trip': null}),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final route =
          (await client.routing.plan(stopsAB) as Success<Route>).value;
      final legs = route.edges.single.itinerary.legs;
      expectFullVehicle(legs[0].vehicle);
      expect(legs[1].vehicle, isNull);
    });

    test('a plan-stream leg maps its vehicle', () {
      final event = parsePlanStreamRecord(
          'chunk',
          chunkJson([
            itineraryJson([
              legJson({'vehicle': vehicleJson})
            ])
          ])) as PlanStreamResult;
      expectFullVehicle(event.itineraries.single.legs.single.vehicle);
    });

    test('NO_INFORMATION wheelchair access is null', () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({
            'vehicle': {
              'id': null,
              'label': null,
              'wheelchairAccessible': 'NO_INFORMATION',
              'airConditioning': null,
              'wifi': null,
              'cardPayment': null,
            }
          }),
          legJson({
            'vehicle': {
              ...vehicleJson,
              'wheelchairAccessible': 'NOT_POSSIBLE',
            }
          }),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final route =
          (await client.routing.plan(stopsAB) as Success<Route>).value;
      final legs = route.edges.single.itinerary.legs;
      final v = legs[0].vehicle!;
      expect(v.id, isNull);
      expect(v.label, isNull);
      expect(v.wheelchairAccessible, isNull);
      expect(v.airConditioning, isNull);
      expect(v.wifi, isNull);
      expect(v.cardPayment, isNull);
      expect(legs[1].vehicle!.wheelchairAccessible,
          WheelchairBoarding.notPossible);
    });

    test('a departure maps its vehicle, apart from the trip\'s access',
        () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {'vehicle': vehicleJson}),
        stoptimeJson('1:T2'),
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final departures =
          (await client.routing.departures('S') as Success<List<Departure>>)
              .value;
      expectFullVehicle(departures[0].vehicle);
      expect(departures[0].wheelchairAccessible, isNull);
      expect(departures[1].vehicle, isNull);
    });

    test('a trip maps its vehicle, and a null vehicle is null', () async {
      final (client, _) =
          makeClient((_) => resp(tripJson(const [], {'vehicle': vehicleJson})));
      final trip = (await client.routing.trip('T1', '2026-08-21')
              as Success<TripDetails>)
          .value;
      expectFullVehicle(trip.vehicle);

      final (client2, _) = makeClient((_) => resp(tripJson(const [])));
      final bare = (await client2.routing.trip('T1', '2026-08-21')
              as Success<TripDetails>)
          .value;
      expect(bare.vehicle, isNull);
    });

    test(
        'a trip update maps a measured, an estimated and a never-measured progress, a fraction left out as null, and none as null',
        () async {
      final body = jsonEncode({
        'serviceDate': '2026-07-15',
        'tripUpdates': [
          {
            'tripId': '1:T1',
            'stopTimeUpdates': [],
            'progress': {
              'type': 'measured',
              'stopSequence': 5,
              'departed': true,
              'fraction': 0.4,
              'timestamp': 1790056790,
              'lastMeasured': {'stopSequence': 5, 'timestamp': 1790056790},
            },
          },
          {
            'tripId': '1:T2',
            'stopTimeUpdates': [],
            'progress': {
              'type': 'estimated',
              'stopSequence': 7,
              'departed': true,
              'fraction': 0.25,
              'timestamp': 1790056900,
              'lastMeasured': {'stopSequence': 6, 'timestamp': 1790056700},
            },
          },
          {
            'tripId': '1:T3',
            'stopTimeUpdates': [],
            'progress': {
              'type': 'estimated',
              'stopSequence': 1,
              'departed': false,
              'timestamp': 1790056800,
              'lastMeasured': null,
            },
          },
          {
            'tripId': '1:T4',
            'stopTimeUpdates': [],
            'progress': {
              'type': 'predicted',
              'stopSequence': 2,
              'departed': false,
              'timestamp': 1790056800,
              'lastMeasured': null,
            },
          },
          {'tripId': '1:T5', 'stopTimeUpdates': []},
        ],
        'missing': [],
      });
      final (client, _) = makeClient((_) => resp(body));
      final updates = (await client.realtime.tripUpdates(
                  '2026-07-15', ['1:T1', '1:T2', '1:T3', '1:T4', '1:T5'])
              as Success<TripUpdates>)
          .value
          .tripUpdates;

      final measured = updates[0].progress!;
      expect(measured.type, TripProgressType.measured);
      expect(measured.stopSequence, 5);
      expect(measured.departed, true);
      expect(measured.fraction, 0.4);
      expect(measured.timestampEpochMs, 1790056790000);
      expect(measured.lastMeasured!.stopSequence, 5);
      expect(measured.lastMeasured!.timestampEpochMs, 1790056790000);
      expect(updates[0].toJson()['progress'], {
        'type': 'measured',
        'stopSequence': 5,
        'departed': true,
        'fraction': 0.4,
        'timestampEpochMs': 1790056790000,
        'lastMeasured': {
          'stopSequence': 5,
          'timestampEpochMs': 1790056790000,
        },
      });

      final estimated = updates[1].progress!;
      expect(estimated.type, TripProgressType.estimated);
      expect(estimated.stopSequence, 7);
      expect(estimated.fraction, 0.25);
      expect(estimated.timestampEpochMs, 1790056900000);
      expect(estimated.lastMeasured!.stopSequence, 6);
      expect(estimated.lastMeasured!.timestampEpochMs, 1790056700000);

      final neverMeasured = updates[2].progress!;
      expect(neverMeasured.type, TripProgressType.estimated);
      expect(neverMeasured.stopSequence, 1);
      expect(neverMeasured.departed, false);
      expect(neverMeasured.fraction, isNull);
      expect(neverMeasured.timestampEpochMs, 1790056800000);
      expect(neverMeasured.lastMeasured, isNull);
      expect(updates[2].toJson()['progress']['lastMeasured'], isNull);

      expect(updates[3].progress!.type, TripProgressType.unknown);

      expect(updates[4].progress, isNull);
    });

    test('a trip update maps a present, partial and absent vehicle', () async {
      final body = jsonEncode({
        'serviceDate': '2026-07-15',
        'tripUpdates': [
          {
            'tripId': '1:T1',
            'stopTimeUpdates': [],
            'vehicle': {
              'id': '1:V7',
              'label': '7123',
              'wheelchairAccessible': 'WHEELCHAIR_ACCESSIBLE',
              'airConditioning': true,
              'wifi': false,
              'cardPayment': true,
            },
          },
          {
            'tripId': '1:T2',
            'stopTimeUpdates': [],
            'vehicle': {'id': '1:V8', 'wheelchairAccessible': 'UNKNOWN'},
          },
          {
            'tripId': '1:T3',
            'stopTimeUpdates': [],
            'vehicle': {'wheelchairAccessible': 'WHEELCHAIR_INACCESSIBLE'},
          },
          {'tripId': '1:T4', 'stopTimeUpdates': []},
        ],
        'missing': [],
      });
      final (client, _) = makeClient((_) => resp(body));
      final updates = (await client.realtime
                  .tripUpdates('2026-07-15', ['1:T1', '1:T2', '1:T3', '1:T4'])
              as Success<TripUpdates>)
          .value
          .tripUpdates;

      final full = updates[0].vehicle!;
      expect(full.id, '1:V7');
      expect(full.label, '7123');
      expect(full.wheelchairAccessible, WheelchairBoarding.possible);
      expect(full.airConditioning, true);
      expect(full.wifi, false);
      expect(full.cardPayment, true);
      expect(updates[0].toJson()['vehicle'], {
        'id': '1:V7',
        'label': '7123',
        'wheelchairAccessible': 'POSSIBLE',
        'airConditioning': true,
        'wifi': false,
        'cardPayment': true,
      });

      final partial = updates[1].vehicle!;
      expect(partial.id, '1:V8');
      expect(partial.label, isNull);
      expect(partial.wheelchairAccessible, isNull);
      expect(partial.airConditioning, isNull);
      expect(partial.wifi, isNull);
      expect(partial.cardPayment, isNull);

      expect(updates[2].vehicle!.id, isNull);
      expect(updates[2].vehicle!.wheelchairAccessible,
          WheelchairBoarding.notPossible);

      expect(updates[3].vehicle, isNull);
      expect(updates[3].toJson()['vehicle'], isNull);
    });
  });

  group('trip continuations', () {
    Json continuationJson(String tripId, Json o) => {
          'trip': {'gtfsId': tripId, 'bikesAllowed': 'ALLOWED'},
          'serviceDate': '2026-08-22',
          'route': routeJson('1:R65', {
            'shortName': '65',
            'longName': 'Řečkovice - Záhřebská',
            'mode': 'TRAM',
            'color': '2C82C8',
            'textColor': 'FFFFFF',
          }),
          'tripHeadsign': 'Řečkovice',
          'handOffGeometry': null,
          ...o,
        };

    Future<TripDetails> decode(Json o) async {
      final (client, _) = makeClient((_) => resp(tripJson(const [], o)));
      return ((await client.routing.trip('1:T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
    }

    test('a trip maps both continuations, with and without a hand-off path',
        () async {
      final trip = await decode({
        'continuesAs': continuationJson('1:T2', {
          'handOffGeometry': {
            'points': '_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI',
            'length': 3,
          },
        }),
        'continuesFrom': continuationJson('1:T0', {
          'serviceDate': '2026-08-21',
          'route': routeJson('1:R12', {
            'shortName': null,
            'longName': null,
            'mode': 'BUS',
            'color': null,
            'textColor': null,
          }),
          'tripHeadsign': null,
        }),
      });

      final next = trip.continuesAs!;
      expect(next.gtfsId, '1:T2');
      expect(next.serviceDate, '2026-08-22');
      expect(next.routeGtfsId, '1:R65');
      expect(next.routeShortName, '65');
      expect(next.routeLongName, 'Řečkovice - Záhřebská');
      expect(next.routeColor, '2C82C8');
      expect(next.routeTextColor, 'FFFFFF');
      expect(next.mode, TransitMode.tram);
      expect(next.headsign, 'Řečkovice');
      expect(next.handOffGeometry.length, 3);
      expect(next.handOffGeometry[0].lat, closeTo(38.5, 1e-5));
      expect(next.handOffGeometry[0].lon, closeTo(-120.2, 1e-5));
      expect(next.handOffGeometry[2].lat, closeTo(43.252, 1e-5));

      final previous = trip.continuesFrom!;
      expect(previous.gtfsId, '1:T0');
      expect(previous.serviceDate, '2026-08-21');
      expect(previous.routeGtfsId, '1:R12');
      expect(previous.routeShortName, isNull);
      expect(previous.routeLongName, isNull);
      expect(previous.routeColor, isNull);
      expect(previous.routeTextColor, isNull);
      expect(previous.mode, TransitMode.bus);
      expect(previous.headsign, isNull);
      expect(previous.handOffGeometry, isEmpty);
    });

    test('null and absent continuations are null', () async {
      final nulls = await decode({'continuesAs': null, 'continuesFrom': null});
      expect(nulls.continuesAs, isNull);
      expect(nulls.continuesFrom, isNull);

      final absent = await decode(const {});
      expect(absent.continuesAs, isNull);
      expect(absent.continuesFrom, isNull);
    });
  });

  group('warmup', () {
    test(
        'issues one apikey-authenticated GET to /ping and returns the elapsed duration',
        () async {
      final (client, mock) = makeClient((_) => resp('pong'));
      final elapsed = await client.warmup();
      expect(elapsed, isA<Duration>());
      expect(mock.requests.length, 1);
      final req = mock.requests[0];
      expect(req.method, 'GET');
      expect(req.uri.path, '/ping');
      expect(req.headers['apikey'], 'secret-key');
      expect(req.body, isNull);
    });

    test(
        'treats a non-2xx (404 before the route deploys) as a warmed '
        'connection, not a failure', () async {
      final (client, mock) = makeClient((_) => resp('not found', status: 404));
      final elapsed = await client.warmup();
      expect(elapsed, isA<Duration>());
      expect(mock.requests.length, 1);
    });

    test('never throws when the request fails outright', () async {
      final (client, _) = makeClient((_) => throw Exception('connection down'));
      final elapsed = await client.warmup();
      expect(elapsed, isA<Duration>());
    });
  });

  group('enums and polyline', () {
    test('open and closed enum mapping', () {
      expect(TransitMode.fromWire('BUS'), TransitMode.bus);
      expect(TransitMode.fromWire('SOMETHING_NEW'), TransitMode.unknown);
      expect(TransitMode.fromWire(null), isNull);
      expect(
          WheelchairBoarding.fromWire('POSSIBLE'), WheelchairBoarding.possible);
      expect(WheelchairBoarding.fromWire('NO_INFORMATION'), isNull);
      expect(WheelchairBoarding.fromWire(null), isNull);
      expect(WheelchairBoarding.fromWire('SOMETHING_NEW'),
          WheelchairBoarding.unknown);
      expect(BikesAllowed.fromWire('ALLOWED'), BikesAllowed.allowed);
      expect(BikesAllowed.fromWire('NO_INFORMATION'), isNull);
      expect(BikesAllowed.fromWire('SOMETHING_NEW'), BikesAllowed.unknown);
      expect(OccupancyStatus.fromWire('NO_DATA_AVAILABLE'), isNull);
      expect(OccupancyStatus.fromWire('WEIRD'), OccupancyStatus.unknown);
      expect(RealtimeState.fromWire('UPDATED'), RealtimeState.updated);
      expect(RealtimeState.fromWire('SOMETHING_NEW'), RealtimeState.unknown);
      expect(RoutingErrorCode.fromWire('OUTSIDE_BOUNDS'),
          RoutingErrorCode.outsideBounds);
      expect(
          RoutingErrorCode.fromWire('SOMETHING_NEW'), RoutingErrorCode.unknown);
      expect(InputField.fromWire('VIA'), InputField.via);
      expect(InputField.fromWire('FROM_PLACE'), InputField.unknown);
      expect(PickupDropoffType.fromWire('CALL_AGENCY'),
          PickupDropoffType.callAgency);
      expect(PickupDropoffType.fromWire('SOMETHING_NEW'),
          PickupDropoffType.unknown);
    });

    test('an unknown wire value decodes to unknown through the plan mapping',
        () {
      final data = streamPageInfoJson(const {}, [
        {'code': 'SOMETHING_NEW', 'inputField': 'SOMEWHERE', 'description': 'x'}
      ]);
      final done = parsePlanStreamRecord('pageInfo', data) as PlanStreamDone;
      expect(done.routingErrors.single.code, RoutingErrorCode.unknown);
      expect(done.routingErrors.single.inputField, InputField.unknown);
      final chunk = chunkJson([
        itineraryJson([
          legJson({'mode': 'HOVERCRAFT', 'realtimeState': 'SOMETHING_NEW'})
        ])
      ]);
      final leg = (parsePlanStreamRecord('chunk', chunk) as PlanStreamResult)
          .itineraries
          .single
          .legs
          .single;
      expect(leg.mode, TransitMode.unknown);
      expect(leg.realtimeState, RealtimeState.unknown);
    });

    test('wheelchair and bikes decode unknown and NO_INFORMATION in the models',
        () async {
      final data = chunkJson([
        itineraryJson([
          legJson({
            'from': {
              'name': 'A',
              'stop': stopJson('1:A', {'wheelchairBoarding': 'RAMP_ONLY'})
            },
            'to': {
              'name': 'B',
              'stop': stopJson('1:B', {'wheelchairBoarding': 'NO_INFORMATION'})
            },
            'trip': {'gtfsId': '1:T', 'bikesAllowed': 'FOLDING_ONLY'},
          }),
          legJson({
            'trip': {'gtfsId': '1:T2', 'bikesAllowed': 'NO_INFORMATION'},
          }),
        ])
      ]);
      final legs = (parsePlanStreamRecord('chunk', data) as PlanStreamResult)
          .itineraries
          .single
          .legs;
      expect(legs[0].fromWheelchair, WheelchairBoarding.unknown);
      expect(legs[0].toWheelchair, isNull);
      expect(legs[0].bikesAllowed, BikesAllowed.unknown);
      expect(legs[1].bikesAllowed, isNull);

      final (client, _) = makeClient((_) =>
          resp(tripJson(const [], {'wheelchairAccessible': 'SOMETHING_NEW'})));
      final trip = ((await client.routing.trip('T1', '2026-08-21'))
              as Success<TripDetails>)
          .value;
      expect(trip.wheelchairAccessible, WheelchairBoarding.unknown);
    });

    test('polyline decodes the Google example at precision 6', () {
      final points = decodePolyline('_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI');
      expect(points.length, 3);
      expect(points[0].lat, closeTo(38.5, 1e-5));
      expect(points[0].lon, closeTo(-120.2, 1e-5));
      expect(points[2].lat, closeTo(43.252, 1e-5));
    });

    test('client exposes contract version', () {
      final (client, _) = makeClient((_) => resp('{}'));
      expect(client.contractVersion, contractVersion);
    });
  });

  group('plan-stream', () {
    // A `chunk` carries itinerary nodes; realtime delays ride on each leg's estimated{time,delay} +
    // realtimeState + realTime + serviceDate and must land on the domain Leg exactly as the batch plan maps.
    test('chunk maps itineraries with realtime delays', () {
      final data = chunkJson([
        itineraryJson([
          legJson({
            'start': {
              'scheduledTime': '2026-07-15T08:00:00Z',
              'estimated': {'time': '2026-07-15T08:01:00Z', 'delay': 'PT60S'}
            },
            'end': {
              'scheduledTime': '2026-07-15T08:30:00Z',
              'estimated': {'time': '2026-07-15T08:32:00Z', 'delay': 'PT120S'}
            },
            'typicalArrivalDelay': 150,
            'realtimeState': 'UPDATED',
            'realTime': true,
            'serviceDate': '2026-07-15',
            'from': {
              'name': 'Origin',
              'stop': stopJson('1:A', {'platformCode': null})
            },
            'to': {
              'name': 'Dest',
              'stop': stopJson('1:B', {'zoneId': null})
            },
            'route': routeJson('1:R12', {'color': null, 'textColor': null}),
            'interlineWithPreviousLeg': true,
          })
        ], {
          'numberOfTransfers': 1
        })
      ]);
      final event = parsePlanStreamRecord('chunk', data);
      expect(event, isA<PlanStreamResult>());
      final result = event as PlanStreamResult;

      final itinerary = result.itineraries.single;
      expect(itinerary.numberOfTransfers, 1);
      expect(itinerary.durationSeconds, 1800);

      final leg = itinerary.legs.single;
      expect(leg.mode, TransitMode.bus);
      expect(leg.startDelay, const Duration(seconds: 60));
      expect(leg.endDelay, const Duration(seconds: 120));
      expect(leg.typicalArrivalDelay, const Duration(seconds: 150));
      expect(leg.interlineWithPreviousLeg, true);
      expect(leg.startEstimated, '2026-07-15T08:01:00Z');
      expect(leg.isRealtime, true);
      expect(leg.realtimeState, RealtimeState.updated);
      expect(leg.serviceDate, '2026-07-15');
      expect(leg.fromGtfsId, '1:A');
      expect(leg.toGtfsId, '1:B');
      expect(leg.routeGtfsId, '1:R12');
      // Null display fields stay null.
      expect(leg.routeColor, isNull);
      expect(leg.routeTextColor, isNull);
      expect(leg.fromPlatformCode, isNull);
      expect(leg.toZoneId, isNull);
    });

    // The `pageInfo` frame is the terminal event: it maps to PlanStreamDone carrying the continuation cursors.
    test('pageInfo maps to a terminal Done with continuation cursors', () {
      const data =
          '{ "startCursor": "c-prev", "endCursor": "c-next", "hasNextPage": true, "hasPreviousPage": false, "searchWindowUsed": "PT1H", "routingErrors": [] }';
      final event = parsePlanStreamRecord('pageInfo', data);
      expect(event, isA<PlanStreamDone>());
      final page = (event as PlanStreamDone).pageInfo;
      expect(page.startCursor, 'c-prev');
      expect(page.endCursor, 'c-next');
      expect(page.hasNextPage, true);
      expect(page.hasPreviousPage, false);
      expect(page.searchWindowUsed, 'PT1H');
      expect(event.routingErrors, isEmpty);
    });

    // Routing outcomes ride on the terminal pageInfo, shaped like the batch plan's routingErrors.
    test('pageInfo carries routing errors on the terminal Done', () {
      final data = streamPageInfoJson(const {}, [
        {
          'code': 'OUTSIDE_SERVICE_PERIOD',
          'inputField': 'DATE_TIME',
          'description': 'outside the feed'
        },
        {
          'code': 'LOCATION_NOT_FOUND',
          'inputField': 'FROM',
          'description': 'unknown stop'
        },
      ]);
      final event = parsePlanStreamRecord('pageInfo', data) as PlanStreamDone;
      expect(event.routingErrors.length, 2);
      expect(
          event.routingErrors[0].code, RoutingErrorCode.outsideServicePeriod);
      expect(event.routingErrors[0].inputField, InputField.dateTime);
      expect(event.routingErrors[0].description, 'outside the feed');
      expect(event.routingErrors[1].code, RoutingErrorCode.locationNotFound);
      expect(event.routingErrors[1].inputField, InputField.from);
    });

    test('done telemetry is ignored', () {
      const data =
          '{ "iterations": 3, "windowSeconds": 3600, "resultCount": 5, "stoppedBy": "targetResults" }';
      expect(parsePlanStreamRecord('done', data), isNull);
    });

    test('heartbeats and unknown events, error included, are ignored', () {
      expect(parsePlanStreamRecord('message', ''), isNull);
      expect(parsePlanStreamRecord('weird', '{ "x": 1 }'), isNull);
      expect(
          parsePlanStreamRecord(
              'error', '{"code":"bad_request","message":"x is invalid"}'),
          isNull);
    });

    test('a chunk or pageInfo off the contract is a decoding failure', () {
      for (final (event, data) in [
        ('chunk', '{"results":[]}'),
        ('pageInfo', '{"hasNextPage":true,"hasPreviousPage":false}'),
        ('pageInfo', 'not json'),
      ]) {
        final failure = parsePlanStreamRecord(event, data) as PlanStreamFailure;
        expect(failure.error.code, SpiderErrorCode.decoding, reason: data);
      }
    });

    // Pins the stream request wire shape so a contract regen can't silently rename or reorder its fields.
    test('the stream request serializes to the plan-stream wire shape', () {
      final variables = wire.PlanStreamRequest(
        dateTime:
            wire.PlanDateTimeInput(earliestDeparture: '2026-07-15T08:00:00Z'),
        origin: wire.PlanLabeledLocationInput(
            location: wire.PlanLocationInput(
                stopLocation:
                    wire.PlanStopLocationInput(stopLocationId: '1:A'))),
        destination: wire.PlanLabeledLocationInput(
            location: wire.PlanLocationInput(
                coordinate:
                    wire.PlanCoordinateInput(latitude: 49.2, longitude: 16.6))),
        via: [
          wire.PlanViaLocationInput(
              passThrough: wire.PlanPassThroughViaLocationInput(
                  stopLocationIds: ['1:V']))
        ],
        targetResults: 5,
        maxWindow: 'PT3H',
        reliability: wire.Reliability.safe,
      );
      expect(jsonDecode(jsonEncode(variables)), {
        'dateTime': {'earliestDeparture': '2026-07-15T08:00:00Z'},
        'origin': {
          'location': {
            'stopLocation': {'stopLocationId': '1:A'}
          }
        },
        'destination': {
          'location': {
            'coordinate': {'latitude': 49.2, 'longitude': 16.6}
          }
        },
        'via': [
          {
            'passThrough': {
              'stopLocationIds': ['1:V']
            }
          }
        ],
        'targetResults': 5,
        'maxWindow': 'PT3H',
        'reliability': 'SAFE',
      });
    });

    test(
        'planStream emits Result then a terminal Done over SSE (dropping the '
        'done telemetry) and posts the REST body, no cursors', () async {
      final frames = 'event: chunk\n'
          'data: ${chunkJson([
            itineraryJson([
              legJson({'typicalArrivalDelay': null})
            ])
          ])}\n'
          '\n'
          ': heartbeat\n'
          '\n'
          'event: pageInfo\n'
          'data: ${streamPageInfoJson({
            'endCursor': 'c-next',
            'hasNextPage': true
          })}\n'
          '\n'
          'event: done\n'
          'data: {"iterations":1,"windowSeconds":1800,"resultCount":1,"stoppedBy":"targetResults"}\n'
          '\n';
      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200,
              {'content-type': 'text/event-stream'},
              Stream.value(utf8.encode(frames))));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));

      final events = await client.routing
          .planStream(stopsAB, targetResults: 4, maxWindowMinutes: 180)
          .toList();

      expect(events.length, 2);
      expect(events[0], isA<PlanStreamResult>());
      final leg =
          (events[0] as PlanStreamResult).itineraries.single.legs.single;
      expect(leg.mode, TransitMode.bus);
      expect(leg.typicalArrivalDelay, isNull);
      expect(leg.interlineWithPreviousLeg, false);
      final done = events[1] as PlanStreamDone;
      expect(done.pageInfo.endCursor, 'c-next');
      expect(done.pageInfo.hasNextPage, true);

      final req = mock.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.path, '/routing/v1/plan-stream');
      expect(req.headers['apikey'], 'secret-key');
      expect(req.headers['accept'], 'text/event-stream');
      expect(req.headers['content-type'], 'application/json');
      expect(req.headers['x-spider-contract-version'], contractVersion);
      final vars = bodyOf(req);
      expect(vars.containsKey('id'), false);
      expect(vars.containsKey('variables'), false);
      expect(vars.containsKey('after'), false);
      expect(vars.containsKey('before'), false);
      expect(vars.containsKey('reliability'), false);
      expect(vars.containsKey('searchWindow'), false);
      expect(vars['targetResults'], 4);
      expect(vars['maxWindow'], 'PT180M');
    });

    test('planStream maps the typical start arrival delay, null when absent',
        () async {
      final frames = 'event: chunk\n'
          'data: ${chunkJson([
            itineraryJson([
              legJson({'typicalStartArrivalDelay': 120}),
              legJson({'typicalStartArrivalDelay': null}),
            ])
          ])}\n'
          '\n'
          'event: pageInfo\n'
          'data: ${streamPageInfoJson({})}\n'
          '\n';
      final (client, _) = makeStreamClient(200, frames);
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      final legs = (events[0] as PlanStreamResult).itineraries.single.legs;
      expect(legs[0].typicalStartArrivalDelay, const Duration(seconds: 120));
      expect(legs[1].typicalStartArrivalDelay, isNull);
    });

    test('planStream sends reliability when set', () async {
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      await client.routing
          .planStream(
              const PlanOptions(
                  origin: Location.stop('A'),
                  destination: Location.stop('B'),
                  reliability: Reliability.verySafe),
              targetResults: 5,
              maxWindowMinutes: 120)
          .toList();
      expect(bodyOf(mock.requests.single)['reliability'], 'VERY_SAFE');
    });

    test('planStream rejects a max window under 2 h without a request',
        () async {
      for (final options in [
        stopsAB,
        PlanOptions(
            origin: const Location.stop('A'),
            destination: const Location.stop('B'),
            arriveBy: DateTime.utc(2026, 7, 15, 9)),
      ]) {
        final (client, mock) = makeStreamClient(200, '');
        final events = await client.routing
            .planStream(options, targetResults: 5, maxWindowMinutes: 119)
            .toList();
        final error = (events.single as PlanStreamFailure).error;
        expect(error.code, SpiderErrorCode.badRequest);
        expect(error.field, 'maxWindow');
        expect(error.message, 'maxWindow is out of range');
        expect(mock.requests, isEmpty);
      }
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      expect(events.single, isA<PlanStreamDone>());
      expect(bodyOf(mock.requests.single)['maxWindow'], 'PT120M');
    });

    test('planStream checks via limits without a request', () async {
      final (client, mock) = makeStreamClient(200, '');
      final events = await client.routing
          .planStream(
              const PlanOptions(
                  origin: Location.stop('A'),
                  destination: Location.stop('B'),
                  via: [ViaLocation.passThrough([])]),
              targetResults: 5,
              maxWindowMinutes: 120)
          .toList();
      expect((events.single as PlanStreamFailure).error.field, 'via');
      expect(mock.requests, isEmpty);
    });

    test('planStream rejects a coordinate visit as via is invalid', () async {
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      final events = await client.routing
          .planStream(
              const PlanOptions(
                  origin: Location.stop('A'),
                  destination: Location.stop('B'),
                  via: [ViaLocation.visit(Location.coordinate(49.2, 16.6))]),
              targetResults: 5,
              maxWindowMinutes: 120)
          .toList();
      final error = (events.single as PlanStreamFailure).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.field, 'via');
      expect(error.message, 'via is invalid');
      expect(mock.requests, isEmpty);
    });

    test('a 400 before the stream is a badRequest naming the body field',
        () async {
      final (client, _) = makeStreamClient(
          400,
          '{"code":"bad_request","message":"targetResults is required",'
          '"field":"targetResults"}',
          contentType: 'application/json');
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      final error = (events.single as PlanStreamFailure).error;
      expect(error.code, SpiderErrorCode.badRequest);
      expect(error.httpStatus, 400);
      expect(error.field, 'targetResults');
    });

    test('a stream that ends without pageInfo is a network failure', () async {
      for (final body in [
        'event: chunk\n'
            'data: {"frontier":60,"found":0,"finalized":0,"results":[]}\n\n',
        '',
      ]) {
        final (client, _) = makeStreamClient(200, body);
        final events = await client.routing
            .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
            .toList();
        final failure = events.last as PlanStreamFailure;
        expect(failure.error.code, SpiderErrorCode.network, reason: body);
        expect(failure.error.message, contains('without pageInfo'));
        expect(events.whereType<PlanStreamDone>(), isEmpty, reason: body);
      }
    });

    test(
        'nothing follows the terminal event, and the stream is read to its '
        'done', () async {
      var drained = false;
      Stream<List<int>> frames() async* {
        yield utf8.encode(pageInfoFrame);
        await Future<void>.delayed(Duration.zero);
        yield utf8.encode('event: chunk\n'
            'data: {"frontier":60,"found":1,"finalized":1,"results":[]}\n\n'
            '$pageInfoFrame'
            'event: done\n'
            'data: {"iterations":1,"windowSeconds":60,"resultCount":0,"stoppedBy":"targetResults"}\n\n');
        drained = true;
      }

      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200, {'content-type': 'text/event-stream'}, frames()));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      expect(events.single, isA<PlanStreamDone>());
      expect(drained, true);
    });

    test('a connection drop after pageInfo keeps the Done', () async {
      Stream<List<int>> frames() async* {
        yield utf8.encode(pageInfoFrame);
        throw http.ClientException('connection closed');
      }

      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200, {'content-type': 'text/event-stream'}, frames()));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      expect(events.single, isA<PlanStreamDone>());
    });

    test('a connection drop before pageInfo is a network failure', () async {
      Stream<List<int>> frames() async* {
        yield utf8.encode('event: chunk\n'
            'data: {"frontier":60,"found":0,"finalized":0,"results":[]}\n\n');
        throw http.ClientException('connection closed');
      }

      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200, {'content-type': 'text/event-stream'}, frames()));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      expect(events.first, isA<PlanStreamResult>());
      expect((events.last as PlanStreamFailure).error.code,
          SpiderErrorCode.network);
    });

    test('planStreamNext continues forward with after and repeats the request',
        () async {
      final frames = 'event: pageInfo\n'
          'data: ${streamPageInfoJson({
            'startCursor': 'c-prev',
            'endCursor': 'c-next2',
            'hasNextPage': true,
            'hasPreviousPage': true
          })}\n'
          '\n';
      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200,
              {'content-type': 'text/event-stream'},
              Stream.value(utf8.encode(frames))));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));

      final events = await client.routing
          .planStreamNext(stopsAB,
              targetResults: 3, maxWindowMinutes: 240, after: 'c-next')
          .toList();

      expect(events.single, isA<PlanStreamDone>());
      expect((events.single as PlanStreamDone).pageInfo.hasPreviousPage, true);

      final vars = bodyOf(mock.requests.single);
      expect(vars['after'], 'c-next');
      expect(vars.containsKey('before'), false);
      expect(vars['targetResults'], 3);
      expect(vars['maxWindow'], 'PT240M');
    });

    test('planStreamPrevious continues backward with before', () async {
      final frames = 'event: pageInfo\n'
          'data: ${streamPageInfoJson({
            'startCursor': 'c-prev2',
            'endCursor': 'c-next',
            'hasNextPage': true
          })}\n'
          '\n';
      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              200,
              {'content-type': 'text/event-stream'},
              Stream.value(utf8.encode(frames))));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));

      final events = await client.routing
          .planStreamPrevious(stopsAB,
              targetResults: 5, maxWindowMinutes: 120, before: 'c-prev')
          .toList();

      expect(events.single, isA<PlanStreamDone>());
      expect((events.single as PlanStreamDone).pageInfo.hasNextPage, true);

      final vars = bodyOf(mock.requests.single);
      expect(vars['before'], 'c-prev');
      expect(vars.containsKey('after'), false);
    });

    test('every plan stream call sends the exclusion', () async {
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      const options = PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          excludedTransitModes: [TransitMode.tram, TransitMode.walk]);
      await client.routing
          .planStream(options, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      await client.routing
          .planStreamNext(options,
              targetResults: 5, maxWindowMinutes: 120, after: 'c1')
          .toList();
      await client.routing
          .planStreamPrevious(options,
              targetResults: 5, maxWindowMinutes: 120, before: 'c0')
          .toList();
      expect(mock.requests.map((r) => bodyOf(r)['modes']).toList(), [
        for (var i = 0; i < 3; i++)
          {
            'transit': {
              'exclude': ['TRAM']
            }
          }
      ]);
    });

    test('planStream rejects allowed and excluded modes without a request',
        () async {
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      const options = PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          allowedTransitModes: [TransitMode.bus],
          excludedTransitModes: [TransitMode.tram]);
      for (final stream in [
        client.routing
            .planStream(options, targetResults: 5, maxWindowMinutes: 120),
        client.routing.planStreamNext(options,
            targetResults: 5, maxWindowMinutes: 120, after: 'c1'),
        client.routing.planStreamPrevious(options,
            targetResults: 5, maxWindowMinutes: 120, before: 'c0'),
      ]) {
        final error =
            ((await stream.toList()).single as PlanStreamFailure).error;
        expect(error.code, SpiderErrorCode.badRequest);
        expect(error.field, 'modes.transit');
        expect(error.message, 'modes.transit is invalid');
      }
      expect(mock.requests, isEmpty);
    });

    test('planStreamNext and planStreamPrevious send the reliability',
        () async {
      const options = PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          reliability: Reliability.standard);
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      await client.routing
          .planStreamNext(options,
              targetResults: 5, maxWindowMinutes: 120, after: 'c-next')
          .toList();
      await client.routing
          .planStreamPrevious(options,
              targetResults: 5, maxWindowMinutes: 120, before: 'c-prev')
          .toList();
      expect(mock.requests.map((r) => bodyOf(r)['reliability']).toList(),
          ['STANDARD', 'STANDARD']);
    });

    test('planStream surfaces a non-2xx as a terminal failure', () async {
      final mock = MockHttpClient((_) => resp('{}'),
          streamHandler: (_) => SpiderHttpStreamedResponse(
              403,
              const {},
              Stream.value(
                  utf8.encode('{"code":"forbidden","message":"nope"}'))));
      final client = SpiderClient('https://env.api.example.com', 'secret-key',
          SpiderClientOptions(httpClient: mock));

      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();

      expect(events.single, isA<PlanStreamFailure>());
      expect((events.single as PlanStreamFailure).error.code,
          SpiderErrorCode.unauthorized);
    });
  });

  group('plan limits', () {
    const limits = [
      (
        SpiderErrorCode.planningLimitReached,
        'planning_limit_reached',
        'trip planning limit reached'
      ),
      (
        SpiderErrorCode.agreementInactive,
        'agreement_inactive',
        'agreement is not active'
      ),
    ];

    String refusal(String code, String message) =>
        jsonEncode({'error': code, 'message': message});

    // Every buffered call, by surface. Each one here has to fail against the mock's response.
    final calls =
        <String, Future<SpiderResult<Object?>> Function(SpiderClient)>{
      'plan': (c) => c.routing.plan(stopsAB),
      'departures': (c) => c.routing.departures('S'),
      'trip': (c) => c.routing.trip('T1', '2026-08-21'),
      'estimatedDelays': (c) =>
          c.routing.estimatedDelays('1:T1', '2026-08-21', 0),
      'stops.search': (c) => c.stops.search(const StopFilter(name: 'M')),
      'stops.byId': (c) => c.stops.byId('1:S1'),
      'places.search': (c) => c.places.search('Brno'),
      'realtime.vehicles': (c) => c.realtime.vehicles('2026-07-15', ['1:T1']),
      'realtime.vehicleForTrip': (c) =>
          c.realtime.vehicleForTrip('1:T1', '2026-07-15'),
      'realtime.delays': (c) => c.realtime.delays('2026-07-15', ['1:T1']),
      'realtime.alerts': (c) => c.realtime.alerts(),
    };

    Future<SpiderError> errorOf(
        String call, SpiderHttpResponse response) async {
      final (client, _) = makeClient((_) => response);
      final result = await calls[call]!(client);
      expect(result, isA<Failure<Object?>>(), reason: call);
      return result.errorOrNull!;
    }

    test('a 403 refusal maps to its code on every surface', () async {
      for (final (code, serverCode, message) in limits) {
        for (final call in calls.keys) {
          final error = await errorOf(
              call, resp(refusal(serverCode, message), status: 403));
          expect(error.code, code, reason: '$call $serverCode');
          expect(error.httpStatus, 403, reason: '$call $serverCode');
          expect(error.serverCode, serverCode, reason: '$call $serverCode');
          expect(error.message, message, reason: '$call $serverCode');
        }
      }
    });

    test('the body code wins over a rewritten status', () async {
      for (final (code, serverCode, message) in limits) {
        for (final status in [400, 401, 404, 410, 429, 500]) {
          for (final call in calls.keys) {
            final error = await errorOf(
                call, resp(refusal(serverCode, message), status: status));
            expect(error.code, code, reason: '$call $status $serverCode');
            expect(error.httpStatus, status,
                reason: '$call $status $serverCode');
            expect(error.serverCode, serverCode,
                reason: '$call $status $serverCode');
          }
        }
      }
    });

    test('the contract code names the refusal too, before the gateway error',
        () async {
      for (final (code, serverCode, message) in limits) {
        for (final call in calls.keys) {
          final error = await errorOf(
              call,
              resp(
                  jsonEncode({
                    'code': serverCode,
                    'error': 'forbidden',
                    'message': message
                  }),
                  status: 403));
          expect(error.code, code, reason: '$call $serverCode');
          expect(error.serverCode, serverCode, reason: '$call $serverCode');
        }
      }
    });

    test('a 403 without a plan-limit code stays unauthorized', () async {
      for (final body in [
        '',
        '{"error":"forbidden","message":"trip planning limit reached"}',
        '{"message":"agreement is not active"}',
      ]) {
        for (final call in calls.keys) {
          final error = await errorOf(call, resp(body, status: 403));
          expect(error.code, SpiderErrorCode.unauthorized,
              reason: '$call $body');
          expect(error.httpStatus, 403, reason: '$call $body');
        }
      }
    });

    test('the message is the body message', () async {
      final error = await errorOf(
          'departures',
          resp(refusal('agreement_inactive', 'agreement is not active (env)'),
              status: 403));
      expect(error.message, 'agreement is not active (env)');
    });

    test('a refusal without a message keeps the code and its own message',
        () async {
      for (final (code, serverCode, message) in limits) {
        for (final body in [
          {'error': serverCode},
          {'error': serverCode, 'message': ''},
          {'error': serverCode, 'message': '  '},
        ]) {
          final error =
              await errorOf('plan', resp(jsonEncode(body), status: 403));
          expect(error.code, code, reason: '$body');
          expect(error.message, message, reason: '$body');
        }
      }
    });

    test('a refusal message is trimmed', () async {
      final error = await errorOf(
          'plan',
          resp(refusal('agreement_inactive', ' agreement is not active \n'),
              status: 403));
      expect(error.message, 'agreement is not active');
    });

    test('planStream maps a refusal before the stream starts', () async {
      for (final (code, serverCode, message) in limits) {
        final (client, _) = makeStreamClient(403, refusal(serverCode, message),
            contentType: 'application/json');
        final events = await client.routing
            .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
            .toList();
        final error = (events.single as PlanStreamFailure).error;
        expect(error.code, code);
        expect(error.httpStatus, 403);
        expect(error.serverCode, serverCode);
        expect(error.message, message);
      }
    });

    test('planStream keeps a plain 403 unauthorized', () async {
      final (client, _) =
          makeStreamClient(403, '', contentType: 'application/json');
      final events = await client.routing
          .planStream(stopsAB, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      expect((events.single as PlanStreamFailure).error.code,
          SpiderErrorCode.unauthorized);
    });
  });

  group('route preferences', () {
    final pages =
        planJson(pageInfo: {'hasNextPage': true, 'hasPreviousPage': true});

    Future<Json> planBodyWith(PlanOptions options) async {
      final (client, mock) = makeClient((_) => resp(pages));
      await client.routing.plan(options);
      return bodyOf(mock.requests.single);
    }

    PlanOptions withPreferences(RoutePreferences? preferences,
            {int? maxTransfers, bool wheelchairAccessible = false}) =>
        PlanOptions(
            origin: const Location.stop('A'),
            destination: const Location.stop('B'),
            departAt: DateTime.utc(2026, 10, 7, 6),
            maxTransfers: maxTransfers,
            wheelchairAccessible: wheelchairAccessible,
            preferences: preferences);

    test('no preferences and empty preferences send exactly today\'s body',
        () async {
      final bare = await planBodyWith(
          withPreferences(null, maxTransfers: 1, wheelchairAccessible: true));
      for (final preferences in [
        const RoutePreferences(),
        const RoutePreferences(excludedRoutes: [], excludedAgencies: []),
      ]) {
        expect(
            await planBodyWith(withPreferences(preferences,
                maxTransfers: 1, wheelchairAccessible: true)),
            bare);
      }
      expect(
          (await planBodyWith(withPreferences(const RoutePreferences())))
              .containsKey('preferences'),
          isFalse);
    });

    test('every preference lands at its contract path beside the others',
        () async {
      final (client, mock) = makeClient((_) => resp(pages));
      final (streamClient, streamMock) = makeStreamClient(200, pageInfoFrame);
      final options = withPreferences(
          const RoutePreferences(
            walkSpeed: 1.2,
            walkReluctance: 4.5,
            boardCost: 600,
            transferCost: 300,
            transferSlack: Duration(minutes: 2),
            waitReluctance: 0.5,
            boardSlack: Duration(seconds: 30),
            alightSlack: Duration(hours: 1),
            excludedRoutes: ['1:L4', '1:L9'],
            excludedAgencies: ['1:DPMB'],
          ),
          maxTransfers: 2,
          wheelchairAccessible: true);
      await client.routing.plan(options);
      await streamClient.routing
          .planStream(options, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      const expected = {
        'street': {
          'walk': {'speed': 1.2, 'reluctance': 4.5, 'boardCost': 600}
        },
        'transit': {
          'transfer': {'cost': 300, 'slack': 'PT2M', 'maximumTransfers': 3},
          'board': {'waitReluctance': 0.5, 'slack': 'PT30S'},
          'alight': {'slack': 'PT1H'},
          'filters': [
            {
              'exclude': [
                {
                  'routes': ['1:L4', '1:L9']
                },
                {
                  'agencies': ['1:DPMB']
                }
              ]
            }
          ]
        },
        'accessibility': {
          'wheelchair': {'enabled': true}
        }
      };
      expect(bodyOf(mock.requests.single)['preferences'], expected);
      expect(bodyOf(streamMock.requests.single)['preferences'], expected);
    });

    test('a single preference sends only its own branch', () async {
      Future<Object?> preferencesOf(RoutePreferences preferences) async =>
          (await planBodyWith(withPreferences(preferences)))['preferences'];

      expect(
          await preferencesOf(
              const RoutePreferences(transferSlack: Duration.zero)),
          {
            'transit': {
              'transfer': {'slack': 'PT0S'}
            }
          });
      expect(await preferencesOf(const RoutePreferences(walkSpeed: 0.1)), {
        'street': {
          'walk': {'speed': 0.1}
        }
      });
      expect(
          await preferencesOf(const RoutePreferences(
              excludedRoutes: [], excludedAgencies: ['1:A'])),
          {
            'transit': {
              'filters': [
                {
                  'exclude': [
                    {
                      'agencies': ['1:A']
                    }
                  ]
                }
              ]
            }
          });
    });

    test('slacks go out as ISO-8601 durations', () async {
      for (final (slack, iso) in [
        (Duration.zero, 'PT0S'),
        (const Duration(seconds: 45), 'PT45S'),
        (const Duration(minutes: 1, seconds: 30), 'PT1M30S'),
        (const Duration(minutes: 5), 'PT5M'),
        (const Duration(milliseconds: 1500), 'PT1.5S'),
        (const Duration(hours: 1), 'PT1H'),
      ]) {
        final preferences = (await planBodyWith(withPreferences(
            RoutePreferences(boardSlack: slack))))['preferences'] as Map;
        expect(((preferences['transit'] as Map)['board'] as Map)['slack'], iso,
            reason: '$slack');
      }
    });

    test('a preference out of its range fails with its path without a request',
        () async {
      final outOfRange = [
        (
          const RoutePreferences(walkSpeed: 0.09),
          'preferences.street.walk.speed'
        ),
        (
          const RoutePreferences(walkSpeed: double.infinity),
          'preferences.street.walk.speed'
        ),
        (
          const RoutePreferences(walkSpeed: double.nan),
          'preferences.street.walk.speed'
        ),
        (
          const RoutePreferences(walkReluctance: 100001),
          'preferences.street.walk.reluctance'
        ),
        (
          const RoutePreferences(boardCost: -1),
          'preferences.street.walk.boardCost'
        ),
        (
          const RoutePreferences(transferCost: 1000001),
          'preferences.transit.transfer.cost'
        ),
        (
          const RoutePreferences(transferSlack: Duration(seconds: -1)),
          'preferences.transit.transfer.slack'
        ),
        (
          const RoutePreferences(waitReluctance: 0),
          'preferences.transit.board.waitReluctance'
        ),
        (
          const RoutePreferences(boardSlack: Duration(minutes: 61)),
          'preferences.transit.board.slack'
        ),
        (
          const RoutePreferences(alightSlack: Duration(hours: 1, seconds: 1)),
          'preferences.transit.alight.slack'
        ),
      ];
      for (final (preferences, field) in outOfRange) {
        final (client, mock) = makeClient((_) => resp(pages));
        final (streamClient, streamMock) = makeStreamClient(200, pageInfoFrame);
        final options = withPreferences(preferences);
        final plan = await client.routing.plan(options);
        final streamed = await streamClient.routing
            .planStream(options, targetResults: 5, maxWindowMinutes: 120)
            .toList();
        for (final error in [
          (plan as Failure<Route>).error,
          (streamed.single as PlanStreamFailure).error,
        ]) {
          expect(error.code, SpiderErrorCode.badRequest, reason: field);
          expect(error.field, field);
          expect(error.message, '$field is out of range');
        }
        expect(mock.requests, isEmpty);
        expect(streamMock.requests, isEmpty);
      }
    });

    test('the bounds themselves are accepted', () async {
      final (client, mock) = makeClient((_) => resp(pages));
      final result = await client.routing.plan(withPreferences(
          const RoutePreferences(
              walkSpeed: 0.1,
              walkReluctance: 100000,
              boardCost: 0,
              transferCost: 1000000,
              transferSlack: Duration.zero,
              waitReluctance: 0.1,
              boardSlack: Duration(hours: 1),
              alightSlack: Duration(hours: 1))));
      expect(result, isA<Success<Route>>());
      expect(mock.requests, hasLength(1));
    });

    test('preferences and transitOnly reach every plan call and continuation',
        () async {
      final (client, mock) = makeClient((_) => resp(pages));
      final (streamClient, streamMock) = makeStreamClient(200, pageInfoFrame);
      final options = PlanOptions(
          origin: const Location.stop('A'),
          destination: const Location.stop('B'),
          transitOnly: true,
          preferences: const RoutePreferences(
              walkSpeed: 1.0,
              transferSlack: Duration(minutes: 3),
              excludedRoutes: ['1:L4']));
      final first =
          (await client.routing.plan(options) as Success<Route>).value;
      await client.routing.planNext(first);
      await client.routing.planPrevious(first);
      await client.routing.plan(stopsAB);
      await streamClient.routing
          .planStream(options, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      await streamClient.routing
          .planStreamNext(options,
              targetResults: 5, maxWindowMinutes: 120, after: 'c1')
          .toList();
      await streamClient.routing
          .planStreamPrevious(options,
              targetResults: 5, maxWindowMinutes: 120, before: 'c0')
          .toList();
      final bodies = [...mock.requests, ...streamMock.requests].map(bodyOf);
      const preferences = {
        'street': {
          'walk': {'speed': 1.0}
        },
        'transit': {
          'transfer': {'slack': 'PT3M'},
          'filters': [
            {
              'exclude': [
                {
                  'routes': ['1:L4']
                }
              ]
            }
          ]
        }
      };
      expect(bodies.map((b) => b['preferences']).toList(), [
        preferences,
        preferences,
        preferences,
        null,
        preferences,
        preferences,
        preferences
      ]);
      expect(bodies.map((b) => b['modes']).toList(), [
        for (var i = 0; i < 3; i++) {'transitOnly': true},
        null,
        for (var i = 0; i < 3; i++) {'transitOnly': true},
      ]);
    });

    test(
        'transitOnly sends modes.transitOnly beside a mode filter, nothing when false',
        () async {
      PlanOptions modes(
              {bool transitOnly = false,
              List<TransitMode> excluded = const [],
              List<TransitMode> allowed = const []}) =>
          PlanOptions(
              origin: const Location.stop('A'),
              destination: const Location.stop('B'),
              departAt: DateTime.utc(2026, 10, 7, 6),
              transitOnly: transitOnly,
              allowedTransitModes: allowed,
              excludedTransitModes: excluded);

      expect((await planBodyWith(modes(transitOnly: true)))['modes'],
          {'transitOnly': true});
      expect(
          (await planBodyWith(modes(
              transitOnly: true, excluded: const [TransitMode.tram])))['modes'],
          {
            'transitOnly': true,
            'transit': {
              'exclude': ['TRAM']
            }
          });
      expect(
          (await planBodyWith(modes(
              transitOnly: true, allowed: const [TransitMode.bus])))['modes'],
          {
            'transitOnly': true,
            'transit': {
              'transit': [
                {'mode': 'BUS'}
              ]
            }
          });
      expect((await planBodyWith(modes())).containsKey('modes'), isFalse);
      expect(await planBodyWith(modes(transitOnly: false)),
          await planBodyWith(modes()));
    });

    test(
        'numberOfItineraries is first, first after a cursor and last before one',
        () async {
      final (client, mock) = makeClient((_) => resp(pages));
      const sized = PlanOptions(
          origin: Location.stop('A'),
          destination: Location.stop('B'),
          numberOfItineraries: 3);
      final route = (await client.routing.plan(sized) as Success<Route>).value;
      await client.routing.planNext(route);
      await client.routing.planPrevious(route);
      final next = (await client.routing.planNext(route, numberOfItineraries: 1)
              as Success<Route>)
          .value;
      await client.routing.planPrevious(route, numberOfItineraries: 2);
      await client.routing.planNext(next);
      await client.routing.planPrevious(next);
      final unsized =
          (await client.routing.plan(stopsAB) as Success<Route>).value;
      await client.routing.planNext(unsized);
      await client.routing.planPrevious(unsized);
      final bodies = mock.requests.map(bodyOf).toList();
      expect(bodies.map((b) => (b['first'], b['last'])).toList(), [
        (3, null),
        (3, null),
        (null, 3),
        (1, null),
        (null, 2),
        (1, null),
        (null, 1),
        (null, null),
        (null, null),
        (null, null),
      ]);
      expect(bodies.map((b) => (b['after'], b['before'])).toList(), [
        (null, null),
        ('c1', null),
        (null, 'c0'),
        ('c1', null),
        (null, 'c0'),
        ('c1', null),
        (null, 'c0'),
        (null, null),
        ('c1', null),
        (null, 'c0'),
      ]);
    });

    test('the stream ignores numberOfItineraries', () async {
      final (client, mock) = makeStreamClient(200, pageInfoFrame);
      await client.routing
          .planStream(
              const PlanOptions(
                  origin: Location.stop('A'),
                  destination: Location.stop('B'),
                  numberOfItineraries: 3),
              targetResults: 5,
              maxWindowMinutes: 120)
          .toList();
      final body = bodyOf(mock.requests.single);
      expect(body.containsKey('first'), isFalse);
      expect(body.containsKey('last'), isFalse);
      expect(body['targetResults'], 5);
    });
  });

  group('mode reluctance', () {
    final pages =
        planJson(pageInfo: {'hasNextPage': true, 'hasPreviousPage': true});

    Future<Json> planBodyWith(PlanOptions options) async {
      final (client, mock) = makeClient((_) => resp(pages));
      await client.routing.plan(options);
      return bodyOf(mock.requests.single);
    }

    PlanOptions withReluctance(Map<TransitMode, double>? reluctance,
            {List<TransitMode> allowed = const [],
            List<TransitMode> excluded = const []}) =>
        PlanOptions(
            origin: const Location.stop('A'),
            destination: const Location.stop('B'),
            departAt: DateTime.utc(2026, 10, 7, 6),
            allowedTransitModes: allowed,
            excludedTransitModes: excluded,
            preferences: RoutePreferences(modeReluctance: reluctance));

    test('costs go beside exclude in TransitMode declaration order', () async {
      final body = await planBodyWith(withReluctance(
          {TransitMode.tram: 0.5, TransitMode.bus: 2.0},
          excluded: const [TransitMode.rail]));
      expect(body['modes'], {
        'transit': {
          'exclude': ['RAIL'],
          'costs': [
            {'mode': 'BUS', 'reluctance': 2.0},
            {'mode': 'TRAM', 'reluctance': 0.5},
          ]
        }
      });
      expect(body.containsKey('preferences'), isFalse);
    });

    test('costs alone, dropping non-transit modes', () async {
      final body = await planBodyWith(withReluctance({
        TransitMode.trolleybus: 3.0,
        TransitMode.walk: 2.0,
        TransitMode.unknown: 2.0,
        TransitMode.airplane: 0.1,
      }));
      expect(body['modes'], {
        'transit': {
          'costs': [
            {'mode': 'AIRPLANE', 'reluctance': 0.1},
            {'mode': 'TROLLEYBUS', 'reluctance': 3.0},
          ]
        }
      });
    });

    test(
        'with an allow-list each allowed mode carries its own reluctance and '
        'no costs are sent', () async {
      final body = await planBodyWith(withReluctance(
          {TransitMode.bus: 2.0, TransitMode.ferry: 4.0},
          allowed: const [TransitMode.tram, TransitMode.bus]));
      expect(body['modes'], {
        'transit': {
          'transit': [
            {'mode': 'TRAM'},
            {
              'mode': 'BUS',
              'cost': {'reluctance': 2.0}
            },
          ]
        }
      });
    });

    test('a null or empty map sends no costs', () async {
      final bare = await planBodyWith(PlanOptions(
          origin: const Location.stop('A'),
          destination: const Location.stop('B'),
          departAt: DateTime.utc(2026, 10, 7, 6)));
      expect(await planBodyWith(withReluctance(null)), bare);
      expect(await planBodyWith(withReluctance(const {})), bare);
      expect(bare.containsKey('modes'), isFalse);
      expect(
          (await planBodyWith(withReluctance(const {},
              excluded: const [TransitMode.bus])))['modes'],
          {
            'transit': {
              'exclude': ['BUS']
            }
          });
      expect(
          (await planBodyWith(withReluctance(const {TransitMode.walk: 2.0})))
              .containsKey('modes'),
          isFalse);
    });

    test('a reluctance out of range fails without a request', () async {
      final cases = [
        (
          withReluctance({TransitMode.bus: 0.09}),
          'modes.transit.costs.reluctance'
        ),
        (
          withReluctance({TransitMode.bus: 100001}),
          'modes.transit.costs.reluctance'
        ),
        (
          withReluctance({TransitMode.bus: double.nan}),
          'modes.transit.costs.reluctance'
        ),
        (
          withReluctance({TransitMode.bus: double.infinity}),
          'modes.transit.costs.reluctance'
        ),
        (
          withReluctance({TransitMode.bus: 0},
              allowed: const [TransitMode.bus]),
          'modes.transit.transit.cost.reluctance'
        ),
      ];
      for (final (options, field) in cases) {
        final (client, mock) = makeClient((_) => resp(pages));
        final (streamClient, streamMock) = makeStreamClient(200, pageInfoFrame);
        final plan = await client.routing.plan(options);
        final streamed = await streamClient.routing
            .planStream(options, targetResults: 5, maxWindowMinutes: 120)
            .toList();
        for (final error in [
          (plan as Failure<Route>).error,
          (streamed.single as PlanStreamFailure).error,
        ]) {
          expect(error.code, SpiderErrorCode.badRequest, reason: field);
          expect(error.field, field);
          expect(error.message, '$field is out of range');
        }
        expect(mock.requests, isEmpty);
        expect(streamMock.requests, isEmpty);
      }
      final (client, mock) = makeClient((_) => resp(pages));
      expect(
          await client.routing.plan(
              withReluctance({TransitMode.bus: 0.1, TransitMode.tram: 100000})),
          isA<Success<Route>>());
      expect(mock.requests, hasLength(1));
    });

    test('reluctance reaches every plan call and continuation', () async {
      final (client, mock) = makeClient((_) => resp(pages));
      final (streamClient, streamMock) = makeStreamClient(200, pageInfoFrame);
      final options = withReluctance({TransitMode.tram: 0.5});
      final first =
          (await client.routing.plan(options) as Success<Route>).value;
      await client.routing.planNext(first);
      await client.routing.planPrevious(first, numberOfItineraries: 2);
      await streamClient.routing
          .planStream(options, targetResults: 5, maxWindowMinutes: 120)
          .toList();
      final (nextClient, nextMock) = makeStreamClient(200, pageInfoFrame);
      await nextClient.routing
          .planStreamNext(options,
              targetResults: 5, maxWindowMinutes: 120, after: 'c1')
          .toList();
      final (previousClient, previousMock) =
          makeStreamClient(200, pageInfoFrame);
      await previousClient.routing
          .planStreamPrevious(options,
              targetResults: 5, maxWindowMinutes: 120, before: 'c0')
          .toList();
      final bodies = [
        ...mock.requests.map(bodyOf),
        bodyOf(streamMock.requests.single),
        bodyOf(nextMock.requests.single),
        bodyOf(previousMock.requests.single),
      ];
      expect(bodies, hasLength(6));
      for (final body in bodies) {
        expect(body['modes'], {
          'transit': {
            'costs': [
              {'mode': 'TRAM', 'reluctance': 0.5}
            ]
          }
        });
      }
    });
  });

  group('parent stations', () {
    const station = {'gtfsId': '1:ST', 'name': 'Central'};

    test('a leg maps the parent station of each end, null without one',
        () async {
      final body = planJson(itineraries: [
        itineraryJson([
          legJson({
            'from': {
              'name': 'A',
              'stop': stopJson('1:ST-P1', {'parentStation': station}),
              'stopPosition': null
            },
            'to': {
              'name': 'B',
              'stop': stopJson('1:S2', {'parentStation': null}),
              'stopPosition': null
            },
          }),
          legJson({
            'mode': 'WALK',
            'from': {'name': 'B', 'stop': null, 'stopPosition': null},
            'to': {'name': 'C', 'stop': null, 'stopPosition': null},
          }),
        ])
      ]);
      final (client, _) = makeClient((_) => resp(body));
      final legs = (await client.routing.plan(stopsAB) as Success<Route>)
          .value
          .edges
          .single
          .itinerary
          .legs;
      expect(legs[0].fromParentStation,
          const ParentStation(gtfsId: '1:ST', name: 'Central'));
      expect(legs[0].fromParentStation!.gtfsId, '1:ST');
      expect(legs[0].fromParentStation!.name, 'Central');
      expect(legs[0].toParentStation, isNull);
      expect(legs[1].fromParentStation, isNull);
      expect(legs[1].toParentStation, isNull);

      final stream = parsePlanStreamRecord(
          'chunk',
          chunkJson([
            itineraryJson([
              legJson({
                'to': {
                  'name': 'B',
                  'stop': stopJson('1:ST-P2', {'parentStation': station}),
                  'stopPosition': null
                },
              })
            ])
          ])) as PlanStreamResult;
      final streamed = stream.itineraries.single.legs.single;
      expect(streamed.toParentStation,
          const ParentStation(gtfsId: '1:ST', name: 'Central'));
      expect(streamed.fromParentStation, isNull);
    });

    test('a trip stop maps its parent station, null without one', () async {
      final (client, _) = makeClient((_) => resp(tripJson([
            tripStoptimeJson('1:ST-P1', const {}, {'parentStation': station}),
            tripStoptimeJson('1:S2', const {}, {'parentStation': null}),
            tripStoptimeJson('1:S3'),
          ])));
      final stops = (await client.routing.trip('1:T1', '2026-08-21')
              as Success<TripDetails>)
          .value
          .stops;
      expect(stops.map((s) => s.parentStation).toList(), [
        const ParentStation(gtfsId: '1:ST', name: 'Central'),
        null,
        null,
      ]);
    });

    test('stopDepartures for a stop carries the stop and its station',
        () async {
      final body = departuresJson([
        stoptimeJson('1:T1'),
        stoptimeJson('1:T2', {'scheduledDeparture': 36600}),
      ], {
        'gtfsId': '1:ST-P1',
        'name': 'Central',
        'wheelchairBoarding': 'POSSIBLE',
        'parentStation': station,
      });
      final (client, mock) = makeClient((_) => resp(body));
      final result = await client.routing.stopDepartures('1:ST-P1',
          numberOfDepartures: 5,
          startTime:
              DateTime.fromMillisecondsSinceEpoch(1791612000000, isUtc: true),
          timeRangeSeconds: 3600,
          reliability: Reliability.safe,
          excludedModes: const [TransitMode.tram]);
      final stop = (result as Success<StopDepartures>).value;
      expect(stop.gtfsId, '1:ST-P1');
      expect(stop.name, 'Central');
      expect(stop.wheelchairBoarding, WheelchairBoarding.possible);
      expect(stop.parentStation,
          const ParentStation(gtfsId: '1:ST', name: 'Central'));
      expect(
          stop.departures.map((d) => d.tripGtfsId).toList(), ['1:T1', '1:T2']);

      final (departuresClient, departuresMock) = makeClient((_) => resp(body));
      await departuresClient.routing.departures('1:ST-P1',
          numberOfDepartures: 5,
          startTime:
              DateTime.fromMillisecondsSinceEpoch(1791612000000, isUtc: true),
          timeRangeSeconds: 3600,
          reliability: Reliability.safe,
          excludedModes: const [TransitMode.tram]);
      expect(mock.requests.single.uri, departuresMock.requests.single.uri);
      expect(
          bodyOf(mock.requests.single), bodyOf(departuresMock.requests.single));
    });

    test('stopDepartures for a station has no station or wheelchair boarding',
        () async {
      final body = departuresJson([stoptimeJson('1:T1')],
          {'wheelchairBoarding': null, 'parentStation': null});
      final (client, _) = makeClient((_) => resp(body));
      final stop = (await client.routing.stopDepartures('1:ST')
              as Success<StopDepartures>)
          .value;
      expect(stop.gtfsId, '1:ST');
      expect(stop.wheelchairBoarding, isNull);
      expect(stop.parentStation, isNull);
      expect(stop.departures.single.stopGtfsId, '1:ST-P1');
    });

    test('departures still returns the same list', () async {
      final body = departuresJson([
        stoptimeJson('1:T1', {'realtimeDeparture': 36060, 'realtime': true}),
        stoptimeJson('1:T2'),
      ], {
        'parentStation': station
      });
      final (client, _) = makeClient((_) => resp(body));
      final departures = (await client.routing.departures('1:ST-P1')
              as Success<List<Departure>>)
          .value;
      final stop = (await client.routing.stopDepartures('1:ST-P1')
              as Success<StopDepartures>)
          .value;
      expect(departures.map((d) => (d.tripGtfsId, d.realtimeTimeEpochMs)),
          stop.departures.map((d) => (d.tripGtfsId, d.realtimeTimeEpochMs)));
      expect(departures.first.isRealtime, isTrue);
    });

    test(
        'an unknown id is notFound for both calls, and a bad range sends nothing',
        () async {
      final (client, mock) = makeClient((_) => resp('{"stop":null}'));
      final stop = await client.routing.stopDepartures('1:NOPE');
      final list = await client.routing.departures('1:NOPE');
      for (final error in [
        (stop as Failure<StopDepartures>).error,
        (list as Failure<List<Departure>>).error,
      ]) {
        expect(error.code, SpiderErrorCode.notFound);
        expect(error.message, contains('1:NOPE'));
      }
      expect(mock.requests, hasLength(2));
      final ranged =
          await client.routing.stopDepartures('S', timeRangeSeconds: 0);
      expect((ranged as Failure<StopDepartures>).error.field, 'timeRange');
      expect(mock.requests, hasLength(2));
    });
  });
}
