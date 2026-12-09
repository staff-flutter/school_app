// NEW FILE — Live Bus Location Tracking
//
// Kept separate from api_constants.dart so no existing file is modified.
// If you prefer, these lines can later be moved into ApiConstants.

class LiveTrackingConstants {
  // Base path as given in the brief: /api/transport/location-log
  static const String _base = '/api/transport/location-log';

  // 224A: POST /trips/:tripId/start. The backend declares :tripId in the route
  // but ignores it and creates the trip, so we send the placeholder "new".
  // If the backend later changes to /trips/start, change this line ONLY.
  static const String startTrip = '$_base/trips/start';

  // 224B: POST /trips/:tripId/end
  static String endTrip(String tripId) => '$_base/trips/$tripId/end';

  // 224C: PATCH /trips/:tripId/odometer  { openingOdometer, closingOdometer }
  static String odometer(String tripId) => '$_base/trips/$tripId/odometer';

  // 224D: GET /trips/live/:busId  (parent). { ok, ongoing, tripId, busId,
  //       location, trackedKm, tripStartedAt }
  static String liveByBus(String busId) => '$_base/trips/live/$busId';

  // Socket events (must match server)
  static const String evJoin = 'join';   // emit('join', 'bus:<busId>')
  static const String evLeave = 'leave'; // emit('leave', 'bus:<busId>')
  static const String evPing = 'location:ping';
  static const String evUpdate = 'location:update';

  static  String locationHistory(String schoolId,String tripId) => '/api/transport/location-log/trips/location-history/$schoolId/$tripId';

  // Ping timing
  static const Duration movingInterval = Duration(seconds: 15);
  static const Duration idleInterval = Duration(seconds: 60);

  /// Below this speed (metres/second) the bus is treated as "not moving".
  /// 1.0 m/s = 3.6 km/h.
  static const double idleSpeedMps = 1.0;

  /// The bus must be below [idleSpeedMps] for this long before we slow down.
  static const Duration idleAfter = Duration(minutes: 2);

  /// Max pings held in memory while the socket is disconnected.
  /// 40 pings × 15 s = 10 minutes of coverage.
  static const int maxQueuedPings = 40;
}