import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Widget peta Google Maps untuk visualisasi lokasi absensi.
///
/// MURNI PRESENTASIONAL — tidak mengambil data dari Supabase.
/// Semua data kantor diterima dari parent (AttendanceTab) yang sudah
/// me-refresh office_locations setiap 30 detik via checkOfficeRadius().
/// Ketika admin mengubah koordinat, AttendanceTab akan memanggil setState
/// dengan koordinat baru, dan widget ini otomatis menampilkan lokasi terbaru.
class AttendanceMapWidget extends StatefulWidget {
  final double? officeLat;
  final double? officeLng;
  final String? officeName;
  final double? officeRadius;
  final double? distanceToOffice;
  final bool? isInsideOffice;

  const AttendanceMapWidget({
    super.key,
    this.officeLat,
    this.officeLng,
    this.officeName,
    this.officeRadius,
    this.distanceToOffice,
    this.isInsideOffice,
  });

  @override
  State<AttendanceMapWidget> createState() => _AttendanceMapWidgetState();
}

class _AttendanceMapWidgetState extends State<AttendanceMapWidget>
    with WidgetsBindingObserver {
  // ── Map controller ───────────────────────────────────────────────────────────
  GoogleMapController? _mapController;

  // ── User position stream (hanya untuk marker user di peta) ──────────────────
  StreamSubscription<Position>? _positionSub;
  LatLng? _userLatLng;

  // true setelah camera auto-fit pertama kali dijalankan
  bool _didInitialFit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPositionStream();
  }

  @override
  void didUpdateWidget(AttendanceMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Ketika admin mengubah lokasi kantor → koordinat baru diterima dari parent
    // → reset flag dan re-fit kamera ke lokasi terbaru
    if (oldWidget.officeLat != widget.officeLat ||
        oldWidget.officeLng != widget.officeLng) {
      debugPrint('AttendanceMapWidget: office location changed, re-fitting camera');
      debugPrint('  OLD: ${oldWidget.officeLat}, ${oldWidget.officeLng}');
      debugPrint('  NEW: ${widget.officeLat}, ${widget.officeLng}');
      _didInitialFit = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) { _fitAll(); }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSub?.cancel();
    _mapController?.dispose();
    debugPrint('Location listener disposed');
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _positionSub?.pause();
      debugPrint('Map GPS stream paused (app backgrounded)');
    } else if (state == AppLifecycleState.resumed) {
      if (_positionSub?.isPaused ?? false) {
        _positionSub?.resume();
        debugPrint('Map GPS stream resumed');
      }
    }
  }

  // ── GPS stream — HANYA untuk marker user di peta ────────────────────────────

  void _startPositionStream() {
    try {
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 15,
        ),
      ).listen(
        (pos) {
          if (!mounted) { return; }
          setState(() => _userLatLng = LatLng(pos.latitude, pos.longitude));
          if (!_didInitialFit && _mapController != null && widget.officeLat != null) {
            _didInitialFit = true;
            _fitAll();
          }
        },
        onError: (e) {
          debugPrint('Map GPS stream error: $e');
        },
      );
    } catch (e) {
      debugPrint('Map GPS stream start error: $e');
    }
  }

  // ── Camera helpers ───────────────────────────────────────────────────────────

  void _focusUser() {
    if (_mapController == null || _userLatLng == null) { return; }
    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _userLatLng!, zoom: 16),
      ),
    );
  }

  void _focusOffice() {
    if (_mapController == null ||
        widget.officeLat == null ||
        widget.officeLng == null) { return; }
    final radius = widget.officeRadius ?? 100;
    final deg = (radius * 2.5) / 111111;
    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(widget.officeLat! - deg, widget.officeLng! - deg),
          northeast: LatLng(widget.officeLat! + deg, widget.officeLng! + deg),
        ),
        80,
      ),
    );
  }

  void _fitAll() {
    if (_mapController == null ||
        widget.officeLat == null ||
        widget.officeLng == null) { return; }

    final officeLatLng = LatLng(widget.officeLat!, widget.officeLng!);
    final radius = widget.officeRadius ?? 100;
    final radiusDeg = radius / 111111;

    if (_userLatLng == null) {
      _mapController!.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: officeLatLng, zoom: 16),
        ),
      );
      return;
    }

    final distance = widget.distanceToOffice;
    if (distance != null && distance > radius * 5) {
      _mapController!.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: _userLatLng!, zoom: 13),
        ),
      );
      return;
    }

    final sw = LatLng(
      min(widget.officeLat!, _userLatLng!.latitude) - radiusDeg,
      min(widget.officeLng!, _userLatLng!.longitude) - radiusDeg,
    );
    final ne = LatLng(
      max(widget.officeLat!, _userLatLng!.latitude) + radiusDeg,
      max(widget.officeLng!, _userLatLng!.longitude) + radiusDeg,
    );
    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: sw, northeast: ne),
        70,
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.map_rounded,
                    color: Colors.blue.shade600,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Peta Lokasi',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ── Peta ────────────────────────────────────────────────────────────
          SizedBox(
            height: 300,
            width: double.infinity,
            child: _buildMapBody(),
          ),

          // ── Info section ─────────────────────────────────────────────────────
          if (widget.officeLat != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: _buildInfoSection(),
            ),
        ],
      ),
    );
  }

  // ── Map body ─────────────────────────────────────────────────────────────────

  Widget _buildMapBody() {
    // Menunggu parent (AttendanceTab) mengisi data kantor dari Supabase
    if (widget.officeLat == null || widget.officeLng == null) {
      return Container(
        color: Colors.grey.shade100,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                'Memuat data lokasi kantor...',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    final officeLatLng = LatLng(widget.officeLat!, widget.officeLng!);
    final officeName = widget.officeName ?? 'Kantor KORSA';
    final radius = widget.officeRadius ?? 100.0;
    final inside = widget.isInsideOffice;
    final circleColor = inside == true ? Colors.green : Colors.red;

    final distStr = widget.distanceToOffice != null
        ? '${widget.distanceToOffice!.toStringAsFixed(0)} m dari kantor'
        : null;
    final statusStr = inside != null
        ? (inside ? '✓ Dalam area kantor' : '✗ Di luar area kantor')
        : null;
    final userSnippet =
        [distStr, statusStr].whereType<String>().join(' • ').isEmpty
            ? 'Menunggu GPS...'
            : [distStr, statusStr].whereType<String>().join(' • ');

    return Stack(
      children: [
        // ── GoogleMap ──────────────────────────────────────────────────────────
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: officeLatLng,
            zoom: 16,
          ),
          onMapCreated: (controller) {
            _mapController = controller;
            Future.delayed(const Duration(milliseconds: 400), () {
              if (!_didInitialFit && mounted) {
                _didInitialFit = true;
                _fitAll();
              }
            });
          },

          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(
              () => EagerGestureRecognizer(),
            ),
          },

          scrollGesturesEnabled: true,
          zoomGesturesEnabled: true,
          rotateGesturesEnabled: true,
          tiltGesturesEnabled: true,
          zoomControlsEnabled: true,
          compassEnabled: true,
          mapToolbarEnabled: false,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,

          markers: {
            // ── Marker kantor (oranye) ────────────────────────────────────────
            Marker(
              markerId: const MarkerId('office'),
              position: officeLatLng,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueOrange,
              ),
              infoWindow: InfoWindow(
                title: '🏢 $officeName',
                snippet: 'Radius: ${radius.toStringAsFixed(0)} meter',
              ),
            ),
            // ── Marker user (biru) — hanya tampil jika GPS tersedia ───────────
            if (_userLatLng != null)
              Marker(
                markerId: const MarkerId('user'),
                position: _userLatLng!,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueAzure,
                ),
                infoWindow: InfoWindow(
                  title: '📍 Posisi Saya',
                  snippet: userSnippet,
                ),
              ),
          },
          circles: {
            // ── Lingkaran radius kantor ───────────────────────────────────────
            Circle(
              circleId: const CircleId('office_radius'),
              center: officeLatLng,
              radius: radius,
              fillColor: circleColor.withValues(alpha: 0.08),
              strokeColor: circleColor.withValues(alpha: 0.7),
              strokeWidth: 2,
            ),
          },
        ),

        // ── Tombol navigasi peta (kanan bawah) ────────────────────────────────
        Positioned(
          bottom: 60,
          right: 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _NavButton(
                icon: Icons.my_location_rounded,
                label: 'Lokasi Saya',
                color: Colors.blue,
                enabled: _userLatLng != null,
                onTap: _focusUser,
              ),
              const SizedBox(height: 8),
              _NavButton(
                icon: Icons.business_rounded,
                label: 'Kantor',
                color: Colors.orange,
                enabled: true,
                onTap: _focusOffice,
              ),
              const SizedBox(height: 8),
              _NavButton(
                icon: Icons.fit_screen_rounded,
                label: 'Tampilkan Semua',
                color: Colors.teal,
                enabled: true,
                onTap: _fitAll,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Info section ──────────────────────────────────────────────────────────────

  Widget _buildInfoSection() {
    final inside = widget.isInsideOffice;
    final distance = widget.distanceToOffice;
    final radius = widget.officeRadius;

    final statusColor =
        inside != null ? (inside ? Colors.green : Colors.red) : Colors.grey;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: statusColor.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                inside != null
                    ? (inside
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded)
                    : Icons.location_searching_rounded,
                size: 16,
                color: inside != null
                    ? (inside ? Colors.green.shade700 : Colors.red.shade700)
                    : Colors.grey.shade600,
              ),
              const SizedBox(width: 7),
              Text(
                inside != null
                    ? (inside
                          ? 'Anda berada di area kantor'
                          : 'Anda berada di luar area kantor')
                    : 'Menunggu data lokasi...',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: inside != null
                      ? (inside ? Colors.green.shade800 : Colors.red.shade800)
                      : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        Row(
          children: [
            Expanded(
              child: _infoChip(
                icon: Icons.straighten_rounded,
                label: 'Jarak Anda',
                value: distance != null
                    ? '${distance.toStringAsFixed(0)} m'
                    : '- m',
                color: Colors.blue,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _infoChip(
                icon: Icons.radio_button_checked_rounded,
                label: 'Radius Kantor',
                value: radius != null
                    ? '${radius.toStringAsFixed(0)} m'
                    : '- m',
                color: Colors.orange,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _infoChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tombol navigasi peta ──────────────────────────────────────────────────────

class _NavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  const _NavButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      preferBelow: false,
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(10),
        color: enabled ? Colors.white : Colors.grey.shade100,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              icon,
              size: 20,
              color: enabled ? color : Colors.grey.shade400,
            ),
          ),
        ),
      ),
    );
  }
}
