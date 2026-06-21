import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Halaman pengaturan lokasi kantor — khusus Admin/HRD.
///
/// Membaca dan memperbarui tabel [office_locations] yang sudah ada.
/// Tidak ada tabel baru. Semua fitur absensi yang sudah berjalan
/// akan otomatis membaca data terbaru karena AttendanceService
/// tidak melakukan caching — setiap cek GPS memanggil getOfficeLocation()
/// langsung ke Supabase.
class OfficeLocationPage extends StatefulWidget {
  const OfficeLocationPage({super.key});

  @override
  State<OfficeLocationPage> createState() => _OfficeLocationPageState();
}

class _OfficeLocationPageState extends State<OfficeLocationPage> {
  final _supabase = Supabase.instance.client;

  // ── Map controller ───────────────────────────────────────────────────────────
  GoogleMapController? _mapController;

  // ── Data ─────────────────────────────────────────────────────────────────────
  String? _recordId;
  double _lat = -6.2088;
  double _lng = 106.8456;
  double _radius = 100;

  // Kolom opsional — dicek saat load agar tidak UPDATE kolom yang tidak ada
  bool _hasNameColumn = false;
  bool _hasUpdatedAtColumn = false;

  // ── Controllers ──────────────────────────────────────────────────────────────
  final _nameCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();

  // ── State flags ──────────────────────────────────────────────────────────────
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isGettingGps = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _nameCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  // ── Load dari Supabase ───────────────────────────────────────────────────────

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _errorMsg = null;
      });
    }
    try {
      // ORDER BY id ASC → selalu ambil row paling awal (canonical record).
      // Tanpa ORDER BY, PostgreSQL LIMIT 1 tidak deterministik — bisa return
      // row berbeda tiap panggilan jika ada >1 row di office_locations.
      final data = await _supabase
          .from('office_locations')
          .select()
          .order('id', ascending: true)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;

      if (data != null) {
        _recordId = data['id']?.toString();
        _lat = (data['latitude'] as num).toDouble();
        _lng = (data['longitude'] as num).toDouble();
        _radius = ((data['radius_meter'] as num?) ?? 100)
            .toDouble()
            .clamp(20, 500);

        _hasNameColumn = data.containsKey('name');
        _hasUpdatedAtColumn = data.containsKey('updated_at');

        _nameCtrl.text = (data['name'] as String?) ?? '';

        debugPrint('=== KORSA: Load Office ===');
        debugPrint('  id          : $_recordId');
        debugPrint('  lat         : $_lat');
        debugPrint('  lng         : $_lng');
        debugPrint('  radius      : $_radius');
        debugPrint('  hasName     : $_hasNameColumn');
        debugPrint('  hasUpdatedAt: $_hasUpdatedAtColumn');
      } else {
        _nameCtrl.text = 'Kantor KORSA';
        debugPrint('KORSA: Tidak ada record office_locations — akan INSERT saat simpan');
      }

      _latCtrl.text = _lat.toStringAsFixed(6);
      _lngCtrl.text = _lng.toStringAsFixed(6);
      if (showLoading) setState(() => _isLoading = false);
    } catch (e) {
      if (!mounted) return;
      if (showLoading) {
        setState(() {
          _errorMsg = 'Gagal memuat data lokasi kantor.';
          _isLoading = false;
        });
      }
    }
  }

  // ── Long press peta → pindahkan marker ──────────────────────────────────────

  void _onMapLongPress(LatLng pos) {
    setState(() {
      _lat = pos.latitude;
      _lng = pos.longitude;
      _latCtrl.text = _lat.toStringAsFixed(6);
      _lngCtrl.text = _lng.toStringAsFixed(6);
    });
    _mapController?.animateCamera(CameraUpdate.newLatLng(pos));
  }

  // ── Drag marker selesai → update koordinat ───────────────────────────────────

  void _onMarkerDragEnd(LatLng pos) {
    setState(() {
      _lat = pos.latitude;
      _lng = pos.longitude;
      _latCtrl.text = _lat.toStringAsFixed(6);
      _lngCtrl.text = _lng.toStringAsFixed(6);
    });
  }

  // ── Gunakan Lokasi Saya ──────────────────────────────────────────────────────

  Future<void> _useMyLocation() async {
    setState(() => _isGettingGps = true);
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) {
        _snack('GPS tidak aktif. Aktifkan lokasi perangkat terlebih dahulu.',
            isError: true);
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _snack('Izin akses lokasi diperlukan.', isError: true);
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );

      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _latCtrl.text = _lat.toStringAsFixed(6);
        _lngCtrl.text = _lng.toStringAsFixed(6);
      });
      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: LatLng(_lat, _lng), zoom: 17),
        ),
      );
    } catch (_) {
      if (mounted) _snack('Gagal mendapatkan lokasi GPS.', isError: true);
    } finally {
      if (mounted) setState(() => _isGettingGps = false);
    }
  }

  // ── Simpan ke Supabase ───────────────────────────────────────────────────────

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('Nama kantor tidak boleh kosong.', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    // ── Pre-save debug log ─────────────────────────────────────────────────────
    debugPrint('=== KORSA: Save Office Location ===');
    debugPrint('  Operation   : ${_recordId != null ? "UPDATE" : "INSERT"}');
    debugPrint('  _recordId   : $_recordId');
    debugPrint('  latitude    : $_lat');
    debugPrint('  longitude   : $_lng');
    debugPrint('  radius_meter: ${_radius.round()}');
    debugPrint('  name        : $name');
    debugPrint('  hasName col : $_hasNameColumn');
    debugPrint('  hasUpdatedAt: $_hasUpdatedAtColumn');

    try {
      // ── Payload defensif: hanya kolom yang diketahui ada di tabel ────────────
      // Kolom latitude, longitude, radius_meter selalu wajib ada.
      // Kolom name dan updated_at hanya disertakan jika terdeteksi saat _load().
      final Map<String, dynamic> payload = {
        'latitude': _lat,
        'longitude': _lng,
        'radius_meter': _radius.round(),
      };

      if (_hasNameColumn) {
        payload['name'] = name;
      } else {
        debugPrint('  [SKIP] kolom "name" tidak ada di tabel');
      }

      if (_hasUpdatedAtColumn) {
        payload['updated_at'] = DateTime.now().toIso8601String();
      } else {
        debugPrint('  [SKIP] kolom "updated_at" tidak ada di tabel');
      }

      debugPrint('  payload final: $payload');

      if (_recordId != null) {
        // ── UPDATE record yang sudah ada ────────────────────────────────────────
        // .select() wajib agar kita tahu berapa baris yang benar-benar berubah.
        // Tanpa .select(), UPDATE yang tidak menemukan baris (0 rows) tetap
        // mengembalikan 200 OK tanpa error — silent failure.
        final updated = await _supabase
            .from('office_locations')
            .update(payload)
            .eq('id', _recordId!)
            .select();

        debugPrint('  → UPDATE result: ${updated.length} row(s) affected');
        debugPrint('  → Updated data : $updated');

        if (updated.isEmpty) {
          throw Exception(
            'UPDATE tidak mengubah baris apapun. '
            'id "$_recordId" tidak ditemukan di tabel office_locations. '
            'Kemungkinan: row dihapus, atau id tidak cocok.',
          );
        }
      } else {
        // ── INSERT record baru ─────────────────────────────────────────────────
        final insertPayload = Map<String, dynamic>.from(payload)
          ..['name'] = name;
        final res = await _supabase
            .from('office_locations')
            .insert(insertPayload)
            .select('id')
            .single();
        _recordId = res['id']?.toString();
        debugPrint('  → INSERT berhasil — id baru: $_recordId');
      }

      if (!mounted) return;

      // Reload dari Supabase untuk konfirmasi bahwa data benar-benar tersimpan.
      // showLoading: false agar tidak ada loading spinner saat reload.
      await _load(showLoading: false);

      if (!mounted) return;
      _snack('Lokasi kantor berhasil diperbarui');
    } catch (e, stack) {
      // ── Log error asli ke console ─────────────────────────────────────────────
      debugPrint('=== KORSA: SAVE OFFICE ERROR ===');
      debugPrint('  Error: $e');
      debugPrint('  Stack: $stack');

      if (!mounted) return;

      // ── Tampilkan pesan error asli ke user (bukan pesan generic) ────────────
      // Ini memperlihatkan apakah masalahnya: RLS, kolom tidak ada, dll.
      _snack('Gagal menyimpan: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Pengaturan Lokasi Kantor',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMsg != null
              ? _buildErrorState()
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildBanner(),
                          const SizedBox(height: 20),
                          _buildMapCard(),
                          const SizedBox(height: 20),
                          _buildFormCard(),
                          const SizedBox(height: 24),
                          _buildSaveButton(),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  // ── Error state ───────────────────────────────────────────────────────────────

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 56, color: Colors.red.shade300),
          const SizedBox(height: 12),
          Text(_errorMsg!, style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Coba Lagi'),
          ),
        ],
      ),
    );
  }

  // ── Banner ────────────────────────────────────────────────────────────────────

  Widget _buildBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E3A5F), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.location_city_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pengaturan Geofence Kantor',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Tahan lama pada peta atau seret marker untuk memindahkan lokasi. '
                  'Geser slider untuk mengatur radius geofence.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Map card ──────────────────────────────────────────────────────────────────

  Widget _buildMapCard() {
    final markerPos = LatLng(_lat, _lng);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Row(
              children: [
                Icon(Icons.map_rounded, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Peta Lokasi Kantor',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded,
                    size: 13, color: Colors.grey.shade500),
                const SizedBox(width: 5),
                Text(
                  'Tahan lama atau seret marker oranye untuk memindahkan lokasi',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),

          // Google Maps
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(20),
            ),
            child: SizedBox(
              height: 320,
              width: double.infinity,
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: markerPos,
                  zoom: 17,
                ),
                onMapCreated: (controller) {
                  _mapController = controller;
                  Future.delayed(
                    const Duration(milliseconds: 300),
                    () => _mapController?.animateCamera(
                      CameraUpdate.newCameraPosition(
                        CameraPosition(target: markerPos, zoom: 17),
                      ),
                    ),
                  );
                },
                onLongPress: _onMapLongPress,

                // FIX: EagerGestureRecognizer agar map menangkap gesture
                // meskipun berada di dalam SingleChildScrollView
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
                  Marker(
                    markerId: const MarkerId('office'),
                    position: markerPos,
                    draggable: true,
                    onDragEnd: _onMarkerDragEnd,
                    icon: BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueOrange,
                    ),
                    infoWindow: InfoWindow(
                      title:
                          '🏢 ${_nameCtrl.text.isNotEmpty ? _nameCtrl.text : 'Kantor'}',
                      snippet: 'Radius: ${_radius.round()} meter',
                    ),
                  ),
                },
                circles: {
                  Circle(
                    circleId: const CircleId('radius'),
                    center: markerPos,
                    radius: _radius,
                    fillColor: Colors.green.withValues(alpha: 0.10),
                    strokeColor: Colors.green.withValues(alpha: 0.70),
                    strokeWidth: 2,
                  ),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Form card ─────────────────────────────────────────────────────────────────

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              Icon(Icons.tune_rounded, color: Colors.indigo.shade700, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Detail Lokasi',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Nama kantor ────────────────────────────────────────────────────
          _label('Nama Kantor'),
          const SizedBox(height: 6),
          TextField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecor(
              hint: 'Masukkan nama kantor',
              prefix: Icons.business_rounded,
            ),
          ),
          const SizedBox(height: 16),

          // ── Koordinat ──────────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Latitude'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _latCtrl,
                      readOnly: true,
                      decoration: _inputDecor(
                        hint: '-6.208800',
                        prefix: Icons.my_location_rounded,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Longitude'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _lngCtrl,
                      readOnly: true,
                      decoration: _inputDecor(
                        hint: '106.845600',
                        prefix: Icons.my_location_rounded,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              'Koordinat diperbarui otomatis saat Anda menggeser marker atau menggunakan lokasi GPS.',
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
            ),
          ),
          const SizedBox(height: 20),

          // ── Radius slider ──────────────────────────────────────────────────
          _label('Radius Geofence'),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.radio_button_checked_rounded,
                        color: Colors.orange.shade600, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      '${_radius.round()} meter',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '20 – 500 m',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Colors.orange.shade400,
              inactiveTrackColor: Colors.orange.shade100,
              thumbColor: Colors.orange.shade600,
              overlayColor: Colors.orange.withValues(alpha: 0.15),
              trackHeight: 4,
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 10),
            ),
            child: Slider(
              min: 20,
              max: 500,
              value: _radius.clamp(20, 500),
              onChanged: (val) => setState(() => _radius = val),
            ),
          ),

          // Tick labels
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('20 m',
                    style: TextStyle(
                        fontSize: 10, color: Colors.grey.shade400)),
                Text('250 m',
                    style: TextStyle(
                        fontSize: 10, color: Colors.grey.shade400)),
                Text('500 m',
                    style: TextStyle(
                        fontSize: 10, color: Colors.grey.shade400)),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── GPS button ────────────────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isGettingGps ? null : _useMyLocation,
              icon: _isGettingGps
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.blue.shade600,
                      ),
                    )
                  : const Icon(Icons.gps_fixed_rounded),
              label: Text(
                _isGettingGps
                    ? 'Mengambil lokasi GPS...'
                    : 'Gunakan Lokasi Saya Saat Ini',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.blue.shade700,
                side: BorderSide(color: Colors.blue.shade400),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Save button ───────────────────────────────────────────────────────────────

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton.icon(
        onPressed: _isSaving ? null : _save,
        icon: _isSaving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : const Icon(Icons.save_rounded),
        label: Text(
          _isSaving ? 'Menyimpan...' : 'Simpan Perubahan',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2563EB),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
          shadowColor: Colors.blue.withValues(alpha: 0.35),
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────────

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Color(0xFF374151),
      ),
    );
  }

  InputDecoration _inputDecor({
    required String hint,
    required IconData prefix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
      prefixIcon: Icon(prefix, size: 18, color: Colors.grey.shade500),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide:
            const BorderSide(color: Color(0xFF2563EB), width: 1.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
    );
  }
}
