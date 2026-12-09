// Rounded dark "bus dot" marker (same look as the Trip Route page).
// Use it as the child of the bus Marker in live_trip_map.dart.

import 'package:flutter/material.dart';

class BusMarker extends StatelessWidget {
  final double size;
  const BusMarker({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.25),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(Icons.directions_bus_rounded,
          color: Colors.white, size: size * .5),
    );
  }
}