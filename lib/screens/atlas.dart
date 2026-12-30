import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import 'viewer_screen.dart';

class Atlas extends StatefulWidget {
  final List<AssetEntity> items;
  const Atlas(this.items, {super.key});
  @override
  State<Atlas> createState() => _AtlasState();
}

class _AtlasState extends State<Atlas> {
  final points = <Offset, List<AssetEntity>>{};
  final coast = Path();
  bool ready = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: true,
        ),
      ),
    );
    final data = jsonDecode(await rootBundle.loadString('assets/land.geojson'));
    for (final shape in data['features']) {
      for (final ring in shape['geometry']['coordinates']) {
        coast.addPolygon([
          for (final p in ring) Offset(180.0 + p[0], 90.0 - p[1]),
        ], true);
      }
    }
    for (final item in widget.items) {
      if (!mounted) return;
      try {
        final loc = await item.latlngAsync();
        if (loc == null || loc.latitude == 0 && loc.longitude == 0) continue;
        final point = Offset(
          (180 + loc.longitude) * 4,
          (90 - loc.latitude) * 4,
        );
        points.putIfAbsent(point, () => []).add(item);
      } catch (_) {
        continue;
      }
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Places')),
    body: !ready
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              Expanded(
                child: InteractiveViewer(
                  constrained: false,
                  maxScale: 6,
                  minScale: .2,
                  child: SizedBox(
                    width: 1440,
                    height: 720,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _Land(coast)),
                        ),
                        for (final e in points.entries)
                          Positioned(
                            left: e.key.dx - 24,
                            top: e.key.dy - 24,
                            child: IconButton(
                              icon: const Icon(
                                Icons.place,
                                color: Color(0xffffb446),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ViewerScreen(
                                    items: e.value,
                                    initialIndex: 0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    points.isEmpty
                        ? 'No readable GPS coordinates in this selection.'
                        : '${points.length} places · Tap a pin to view · Natural Earth',
                  ),
                ),
              ),
            ],
          ),
  );
}

class _Land extends CustomPainter {
  final Path coast;
  _Land(this.coast);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xff092e30), BlendMode.src);
    canvas.scale(4);
    canvas.drawPath(coast, Paint()..color = const Color(0xff5fb493));
  }

  @override
  bool shouldRepaint(_Land old) => old.coast != coast;
}
