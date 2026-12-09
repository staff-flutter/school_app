// TODO: This component must be called from inside the Daily Trip Log module,
// specifically from the single trip-log screen/component for an individual
// tripId — do NOT call it from this file or any unrelated screen.
// The Daily Trip Log module is not available in this session; wire this in
// manually (or in a later session where that module's files are provided).

// NEW FILE — Live Bus Location Tracking
//
// Live map for ONE trip. Listens to `location:update` on the shared socket
// and moves the bus marker. Uses flutter_map + OpenStreetMap tiles.
//
// ⚠️ OSM tile policy: tile.openstreetmap.org forbids heavy use (e.g. a
// widely distributed app) without permission and may block without notice.
// Fine for testing; before rolling out to many schools, switch the
// urlTemplate below to a paid/self-hosted OSM tile provider.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:school_app/services/tracking_socket_service.dart';

import 'bus_makes.dart';

class LiveTripMap extends StatefulWidget {
  final String tripId;

  /// Optional starting point (e.g. trip.lastLocation from the trip-log API),
  /// so the map is not empty until the first live update arrives.
  final LatLng? initialPosition;

  const LiveTripMap({super.key, required this.tripId, this.initialPosition});

  @override
  State<LiveTripMap> createState() => _LiveTripMapState();
}

class _LiveTripMapState extends State<LiveTripMap> {
  // Chennai as a neutral default centre before the first update.
  static const _fallbackCentre = LatLng(13.0827, 80.2707);

  final _map = MapController();
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _mapReady = false;
  bool _follow = true;

  LatLng? _bus;
  double? _trackedKm;
  double? _speedKmh;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _bus = widget.initialPosition;
    final socket = TrackingSocketService.to..ensureConnected();
    _sub = socket.locationUpdates.listen(_onUpdate);
  }

  // TEMP diagnostics (shown in the info strip while the bus is not found)
  int _eventsSeen = 0;

  static double? _toD(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

  void _onUpdate(Map<String, dynamic> d) {
    _eventsSeen++;
    debugPrint('[MAP] update #$_eventsSeen for tripId=${d['tripId']} '
        '(this map shows ${widget.tripId}) -> $d');

    // Server broadcasts every bus in the school — keep only this trip.
    final rawTrip = d['tripId'] ?? d['trip'];
    final tid = (rawTrip is Map ? rawTrip['_id'] : rawTrip)?.toString();
    if (tid != widget.tripId) {
      if (mounted) setState(() {}); // refresh the event counter
      return;
    }

    // Accept lat/lng, latitude/longitude, or a nested location object.
    final loc = d['location'] is Map
        ? d['location'] as Map
        : (d['lastLocation'] is Map ? d['lastLocation'] as Map : const {});
    final lat = _toD(d['lat'] ?? d['latitude'] ?? loc['lat'] ?? loc['latitude']);
    final lng = _toD(d['lng'] ?? d['lon'] ?? d['longitude'] ?? loc['lng'] ?? loc['longitude']);
    if (lat == null || lng == null) return;

    setState(() {
      _bus = LatLng(lat, lng);
      _trackedKm = _toD(d['trackedKm'] ?? d['distance']);
      // Pings from this app send speed in m/s → × 3.6 = km/h.
      final mps = _toD(d['speed']);
      _speedKmh = mps == null ? null : mps * 3.6;
      _updatedAt = DateTime.tryParse(d['timestamp']?.toString() ?? '')?.toLocal();
    });

    if (_follow && _mapReady) _map.move(_bus!, _map.camera.zoom);
  }

  @override
  void dispose() {
    _sub?.cancel(); // stop listening only; the shared socket stays open
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _bus ?? _fallbackCentre,
            initialZoom: _bus == null ? 11 : 16,
            onMapReady: () => _mapReady = true,
            onPositionChanged: (_, hasGesture) {
              if (hasGesture && _follow) setState(() => _follow = false);
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.school_app.app', // matches the Android applicationId
            ),
            if (_bus != null)
              MarkerLayer(markers: [
                Marker(
                  point: _bus!,
                  width: 48,
                  height: 48,
                  child:  const BusMarker(),
                ),
              ]),
            RichAttributionWidget(attributions: [
              TextSourceAttribution(
                'OpenStreetMap contributors',
                onTap: () => launchUrl(Uri.parse('https://openstreetmap.org/copyright')),
              ),
            ]),
          ],
        ),

        // ── Info strip ──────────────────────────────────────────────────────
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: _bus == null
                  ? Text('Waiting for bus location… (updates received: $_eventsSeen)')
                  : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_trackedKm?.toStringAsFixed(2) ?? '-'} km'),
                  Text('${_speedKmh?.toStringAsFixed(0) ?? '-'} km/h'),
                  Text(_updatedAt == null ? '-' : DateFormat('hh:mm:ss a').format(_updatedAt!)),
                ],
              ),
            ),
          ),
        ),

        // ── Re-centre button (shown after the user pans the map) ────────────
        if (!_follow && _bus != null)
          Positioned(
            right: 16,
            bottom: 40,
            child: FloatingActionButton.small(
              onPressed: () {
                setState(() => _follow = true);
                _map.move(_bus!, 16);
              },
              child: const Icon(Icons.my_location),
            ),
          ),
      ],
    );
  }
}