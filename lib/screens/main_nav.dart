import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'reports.dart';

class _MockFloodZone {
  final String id;
  final String name;
  final String status; // 'flooded' | 'blocked' | 'safe'
  final String depthLabel;
  final String badgeText;
  final LatLng point;
  final String notes;

  const _MockFloodZone({
    required this.id,
    required this.name,
    required this.status,
    required this.depthLabel,
    required this.badgeText,
    required this.point,
    required this.notes,
  });
}

class MainNavScreen extends StatefulWidget {
  const MainNavScreen({super.key});

  @override
  State<MainNavScreen> createState() => _MainNavScreenState();
}

class _MainNavScreenState extends State<MainNavScreen> {
  static const Color _deepOcean = Color(0xFF0B3B75);
  static const Color _vibrantBlue = Color(0xFF2563EB);
  static const Color _skyFocus = Color(0xFF60B5FF);
  static const Color _iceSurface = Color(0xFFEAF4FF);
  static const Color _iceBorder = Color(0xFFDCE8F5);
  static const Color _textDark = Color(0xFF191B23);
  static const Color _textMuted = Color(0xFF434655);

  static const LatLng _baliwagCenter = LatLng(14.9547, 120.9009);

  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  int _selectedTab = 0; // 0: Map, 1: Alerts, 2: Guides, 3: Report
  int _selectedFilter = 0; // 0: Map, 1: Flood Zones, 2: Evacuation
  bool _is3dTilted = false;
  bool _showDetourPreview = true;
  double _simulatedArDepthMeters = 0.45; // UI slider for Flood AR preview

  // Local mock Baliwag flood zones & evacuation spots (no API needed)
  final List<_MockFloodZone> _mockZones = const [
    _MockFloodZone(
      id: 'fz-1',
      name: 'Sabang Lowland Zone',
      status: 'flooded',
      depthLabel: '0.65 m (Knee-deep)',
      badgeText: '12',
      point: LatLng(14.9605, 120.9070),
      notes: 'Standing water reported near low-lying side streets.',
    ),
    _MockFloodZone(
      id: 'fz-2',
      name: 'Poblacion Market Approach',
      status: 'blocked',
      depthLabel: '0.40 m (Ankle/Mid-calf)',
      badgeText: '4',
      point: LatLng(14.9565, 120.8950),
      notes: 'Marked blocked for light vehicles; use blue detour route.',
    ),
    _MockFloodZone(
      id: 'fz-3',
      name: 'Tibag Creek Crossing',
      status: 'flooded',
      depthLabel: '0.50 m',
      badgeText: '',
      point: LatLng(14.9482, 120.8965),
      notes: 'Monitor water rise before crossing.',
    ),
    _MockFloodZone(
      id: 'fz-4',
      name: 'Angat River Gauge Point',
      status: 'flooded',
      depthLabel: '0.80 m',
      badgeText: '',
      point: LatLng(14.9455, 120.9038),
      notes: 'Elevated river level; avoid riverbank shortcuts.',
    ),
    _MockFloodZone(
      id: 'ev-1',
      name: 'Baliwag Evacuation Hub (West)',
      status: 'safe',
      depthLabel: '0.00 m (Dry / Passable)',
      badgeText: '',
      point: LatLng(14.9515, 120.8915),
      notes: 'Elevated assembly area and safe shelter point.',
    ),
  ];

  // Mock blocked street segment vs. safe detour polyline around it
  final List<LatLng> _blockedSegment = const [
    LatLng(14.9547, 120.9009),
    LatLng(14.9560, 120.8975),
    LatLng(14.9565, 120.8950),
  ];

  final List<LatLng> _safeDetourSegment = const [
    LatLng(14.9547, 120.9009),
    LatLng(14.9522, 120.8980),
    LatLng(14.9515, 120.8915),
  ];

  @override
  void dispose() {
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _searchLocation(String query) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return;

    for (final zone in _mockZones) {
      if (zone.name.toLowerCase().contains(trimmed)) {
        _mapController.move(zone.point, 16.0);
        _openZoneSheet(zone);
        return;
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Try searching "Sabang", "Poblacion", "Tibag", or "Evacuation".'),
      ),
    );
  }

  void _toggle3dTilt() {
    setState(() => _is3dTilted = !_is3dTilted);
    _mapController.rotate(_is3dTilted ? -25.0 : 0.0);
  }

  void _openZoneSheet(_MockFloodZone zone) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _iceSurface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      zone.status.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: _textMuted),
                  ),
                ],
              ),
              Text(
                zone.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _deepOcean,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Est. Depth: ${zone.depthLabel}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _vibrantBlue,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                zone.notes,
                style: const TextStyle(fontSize: 14, color: _textDark),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    setState(() => _showDetourPreview = true);
                    Navigator.pop(context);
                    _mapController.move(_baliwagCenter, 15.0);
                  },
                  icon: const Icon(Icons.alt_route),
                  label: const Text('Show Safe Detour on Map'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _vibrantBlue,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openFloodArPreview() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final depthCm = (_simulatedArDepthMeters * 100).round();
            final riskLabel = _simulatedArDepthMeters >= 0.6
                ? 'High Water — Avoid Walking'
                : _simulatedArDepthMeters >= 0.3
                    ? 'Moderate Rise — Use Safe Route'
                    : 'Low / Passable';

            return Container(
              height: MediaQuery.of(context).size.height * 0.78,
              decoration: const BoxDecoration(
                color: _deepOcean,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.view_in_ar, color: _skyFocus),
                        const SizedBox(width: 8),
                        const Text(
                          'Flood AR Preview (UI Mock)',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  // Simulated AR Camera Viewfinder + Water Level Overlay
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color(0xFF1A365D), Color(0xFF0B3B75)],
                                ),
                              ),
                              child: const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.camera_alt_outlined,
                                      color: Colors.white54,
                                      size: 44,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Camera Feed Placeholder\n(Connect ARCore / ARKit later)',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.white70, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Simulated water line rising based on slider
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: (_simulatedArDepthMeters / 1.2).clamp(0.12, 0.75),
                                child: Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: _skyFocus.withValues(alpha: 0.35),
                                    border: const Border(
                                      top: BorderSide(color: _skyFocus, width: 2.5),
                                    ),
                                  ),
                                  padding: const EdgeInsets.all(10),
                                  alignment: Alignment.topLeft,
                                  child: Text(
                                    'Simulated Waterline: ${_simulatedArDepthMeters.toStringAsFixed(2)} m ($depthCm cm)',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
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
                  // Controls & Status Pill
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          riskLabel,
                          style: const TextStyle(
                            color: _deepOcean,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Drag slider to preview water depth overlay:',
                          style: TextStyle(color: _textMuted, fontSize: 13),
                        ),
                        Slider(
                          value: _simulatedArDepthMeters,
                          min: 0.0,
                          max: 1.2,
                          activeColor: _vibrantBlue,
                          inactiveColor: _iceSurface,
                          onChanged: (val) {
                            setModalState(() => _simulatedArDepthMeters = val);
                            setState(() => _simulatedArDepthMeters = val);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<_MockFloodZone> _filteredZones() {
    if (_selectedFilter == 1) {
      return _mockZones.where((z) => z.status != 'safe').toList();
    }
    if (_selectedFilter == 2) {
      return _mockZones.where((z) => z.status == 'safe').toList();
    }
    return _mockZones;
  }

  List<Marker> _buildMapMarkers() {
    final markers = <Marker>[
      Marker(
        point: _baliwagCenter,
        width: 28,
        height: 28,
        child: Container(
          decoration: BoxDecoration(
            color: _vibrantBlue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.5),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
          ),
        ),
      ),
    ];

    for (final zone in _filteredZones()) {
      final isSafe = zone.status == 'safe';
      final hasBadge = zone.badgeText.isNotEmpty;

      markers.add(
        Marker(
          point: zone.point,
          width: hasBadge ? 38 : 34,
          height: hasBadge ? 38 : 34,
          child: GestureDetector(
            onTap: () => _openZoneSheet(zone),
            child: Container(
              decoration: BoxDecoration(
                color: hasBadge
                    ? _vibrantBlue
                    : (isSafe ? Colors.white : _iceSurface),
                shape: BoxShape.circle,
                border: Border.all(
                  color: hasBadge ? Colors.white : _skyFocus,
                  width: 2,
                ),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
              ),
              alignment: Alignment.center,
              child: hasBadge
                  ? Text(
                      zone.badgeText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : Icon(
                      isSafe ? Icons.shield : Icons.water_drop,
                      size: 17,
                      color: isSafe ? _deepOcean : _vibrantBlue,
                    ),
            ),
          ),
        ),
      );
    }

    return markers;
  }

  Widget _buildMapView() {
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: const MapOptions(
            initialCenter: _baliwagCenter,
            initialZoom: 14.5,
            minZoom: 11,
            maxZoom: 18,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.agos.floodmonitor',
            ),
            if (_showDetourPreview)
              PolylineLayer(
                polylines: [
                  // Mock blocked/flooded route segment
                  Polyline(
                    points: _blockedSegment,
                    strokeWidth: 4.5,
                    color: _deepOcean.withValues(alpha: 0.55),
                  ),
                  // Mock safe detour path
                  Polyline(
                    points: _safeDetourSegment,
                    strokeWidth: 5.0,
                    color: _vibrantBlue,
                  ),
                ],
              ),
            MarkerLayer(markers: _buildMapMarkers()),
          ],
        ),

        // Top Search Bar, Filter Chips, and Right Layers/3D Stack
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _iceBorder),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search, color: _deepOcean, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onSubmitted: _searchLocation,
                          style: const TextStyle(fontSize: 15, color: _textDark),
                          decoration: const InputDecoration(
                            hintText: 'Search Baliwag locations...',
                            hintStyle: TextStyle(color: _textMuted, fontSize: 15),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _showDetourPreview = !_showDetourPreview),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _showDetourPreview ? _skyFocus.withValues(alpha: 0.25) : _iceSurface,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.alt_route, color: _deepOcean, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _filterChip(index: 0, label: 'Map', icon: Icons.location_on),
                      const SizedBox(width: 8),
                      _filterChip(index: 1, label: 'Flood Zones', icon: Icons.water_drop),
                      const SizedBox(width: 8),
                      _filterChip(index: 2, label: 'Evacuation', icon: Icons.shield),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _iceBorder),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _mapController.move(_baliwagCenter, 14.5),
                        icon: const Icon(Icons.layers, color: _deepOcean, size: 20),
                        tooltip: 'Reset Baliwag center',
                      ),
                      const SizedBox(width: 28, child: Divider(height: 1, color: _iceBorder)),
                      InkWell(
                        onTap: _toggle3dTilt,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(999)),
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _is3dTilted ? _iceSurface : Colors.transparent,
                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(999)),
                          ),
                          child: const Text(
                            '3D',
                            style: TextStyle(
                              color: _vibrantBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _filterChip({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final selected = _selectedFilter == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : _iceSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? _deepOcean : _iceBorder,
            width: selected ? 1.8 : 1,
          ),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: _deepOcean),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: _deepOcean,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_selectedTab) {
      case 0:
        return _buildMapView();
      case 1:
        return const Center(child: Text('Alerts UI Preview (Mock Advisories)'));
      case 2:
        return const Center(child: Text('Guides UI Preview (Evacuation Checklists)'));
      default:
        return const ReportsScreen();
    }
  }

  Widget _navTabItem({
    required int index,
    required String label,
    required IconData activeIcon,
    required IconData inactiveIcon,
  }) {
    final isActive = _selectedTab == index;
    final color = isActive ? _vibrantBlue : _textMuted;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isActive ? activeIcon : inactiveIcon, color: color, size: 24),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _iceSurface,
      body: _buildTabContent(),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _iceBorder)),
          boxShadow: [
            BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 80,
            child: Row(
              children: [
                Expanded(
                  child: _navTabItem(
                    index: 0,
                    label: 'Map',
                    activeIcon: Icons.location_on,
                    inactiveIcon: Icons.location_on_outlined,
                  ),
                ),
                Expanded(
                  child: _navTabItem(
                    index: 1,
                    label: 'Alerts',
                    activeIcon: Icons.notifications,
                    inactiveIcon: Icons.notifications_outlined,
                  ),
                ),
                Expanded(
                  child: Transform.translate(
                    offset: const Offset(0, -10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _openFloodArPreview,
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: _vibrantBlue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3.5),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.photo_camera,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Flood AR',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _vibrantBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _navTabItem(
                    index: 2,
                    label: 'Guides',
                    activeIcon: Icons.menu_book,
                    inactiveIcon: Icons.menu_book_outlined,
                  ),
                ),
                Expanded(
                  child: _navTabItem(
                    index: 3,
                    label: 'Report',
                    activeIcon: Icons.report_problem,
                    inactiveIcon: Icons.report_problem_outlined,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}