import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FloodReportRecord {
  final String id;
  final String barangay;
  final String severity;
  final double? waterLevelM;
  final String? photoUrl;
  final String description;
  final String status; // 'pending' | 'verified' | 'rejected'
  final DateTime createdAt;

  const FloodReportRecord({
    required this.id,
    required this.barangay,
    required this.severity,
    this.waterLevelM,
    this.photoUrl,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  factory FloodReportRecord.fromMap(Map<String, dynamic> map) {
    final rawWater = map['water_level_m'];
    final parsedWater = rawWater is num
        ? rawWater.toDouble()
        : (rawWater is String ? double.tryParse(rawWater) : null);

    final rawDate = map['created_at'];
    final parsedDate = rawDate is String
        ? (DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now())
        : DateTime.now();

    return FloodReportRecord(
      id: map['id'].toString(),
      barangay: (map['barangay'] ?? 'Unknown Barangay').toString(),
      severity: (map['severity'] ?? 'Moderate').toString(),
      waterLevelM: parsedWater,
      photoUrl: map['photo_url'] as String?,
      description: (map['description'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString().toLowerCase(),
      createdAt: parsedDate,
    );
  }
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const Color _deepOcean = Color(0xFF0B3B75);
  static const Color _vibrantBlue = Color(0xFF2563EB);
  static const Color _skyFocus = Color(0xFF60B5FF);
  static const Color _iceSurface = Color(0xFFEAF4FF);
  static const Color _iceBorder = Color(0xFFDCE8F5);
  static const Color _textDark = Color(0xFF191B23);
  static const Color _textMuted = Color(0xFF434655);

  static const List<String> _baliwagBarangays = [
    'Sabang',
    'Poblacion',
    'Tibag',
    'Bagong Nayon',
    'Concepcion',
    'Pagala',
    'San Jose',
    'Sto. Cristo',
    'Tangos',
    'Tarcan',
  ];

  // Maps UI depth choice -> severity label + approximate water level in meters
  static const Map<String, (String severity, double meters)> _depthPresets = {
    'Ankle-deep (~0.15 m)': ('Low', 0.15),
    'Mid-calf (~0.35 m)': ('Moderate', 0.35),
    'Knee-deep (~0.60 m)': ('High', 0.60),
    'Waist-deep (~1.00 m+)': ('Severe', 1.00),
  };

  final SupabaseClient _supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _notesController = TextEditingController();

  String _selectedBarangay = 'Tibag';
  String _selectedDepthKey = 'Knee-deep (~0.60 m)';
  File? _selectedPhoto;
  String? _photoFileName;
  bool _isPickingPhoto = false;
  bool _isSubmitting = false;
  bool _isLoadingReports = true;
  String? _loadError;

  List<FloodReportRecord> _myReports = [];
  RealtimeChannel? _reportsChannel;

  @override
  void initState() {
    super.initState();
    _loadReports();
    _subscribeToReportUpdates();
  }

  @override
  void dispose() {
    _notesController.dispose();
    if (_reportsChannel != null) {
      _supabase.removeChannel(_reportsChannel!);
    }
    super.dispose();
  }

  void _subscribeToReportUpdates() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    _reportsChannel = _supabase
        .channel('public:reports:user:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reports',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) {
            if (mounted) {
              _loadReports();
            }
          },
        )
        .subscribe();
  }

  Future<void> _loadReports() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _myReports = [];
          _isLoadingReports = false;
          _loadError = 'Sign in to view and track your submitted reports.';
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoadingReports = true;
        _loadError = null;
      });
    }

    try {
      final rows = await _supabase
          .from('reports')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final parsed = (rows as List<dynamic>)
          .map((row) => FloodReportRecord.fromMap(Map<String, dynamic>.from(row as Map)))
          .toList();

      if (!mounted) return;
      setState(() {
        _myReports = parsed;
        _isLoadingReports = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load reports: $e';
        _isLoadingReports = false;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isPickingPhoto || _isSubmitting) return;
    setState(() => _isPickingPhoto = true);

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
      );

      if (!mounted || picked == null) return;

      setState(() {
        _selectedPhoto = File(picked.path);
        _photoFileName = picked.name;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open ${source == ImageSource.camera ? 'camera' : 'gallery'}: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  void _clearSelectedPhoto() {
    setState(() {
      _selectedPhoto = null;
      _photoFileName = null;
    });
  }

  Future<String?> _uploadPhotoToBucket(File file, String userId) async {
    final rawExt = file.path.split('.').last.toLowerCase();
    final ext = (rawExt == 'png' || rawExt == 'webp' || rawExt == 'jpg' || rawExt == 'jpeg')
        ? rawExt
        : 'jpg';
    final storagePath = 'reports/$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await _supabase.storage.from('flood-reports').upload(
          storagePath,
          file,
          fileOptions: const FileOptions(upsert: false),
        );

    // Works if flood-reports is private; if you set flood-reports to Public,
    // you can also use _supabase.storage.from('flood-reports').getPublicUrl(storagePath)
    return _supabase.storage
        .from('flood-reports')
        .createSignedUrl(storagePath, 60 * 60 * 24 * 30);
  }

  Future<void> _submitReport() async {
    if (_isSubmitting) return;

    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in first before submitting a report.')),
      );
      return;
    }

    final notes = _notesController.text.trim();
    if (_selectedPhoto == null && notes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Attach a photo or describe the flood condition first.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      String? photoUrl;
      if (_selectedPhoto != null) {
        photoUrl = await _uploadPhotoToBucket(_selectedPhoto!, user.id);
      }

      final preset = _depthPresets[_selectedDepthKey] ?? ('Moderate', 0.35);

      await _supabase.from('reports').insert({
        'user_id': user.id,
        'barangay': _selectedBarangay,
        'severity': preset.$1,
        'water_level_m': preset.$2,
        'description': notes.isEmpty ? 'Flood photo submitted for CDRRMO review.' : notes,
        'photo_url': photoUrl,
        'status': 'pending',
      });

      if (!mounted) return;

      setState(() {
        _selectedPhoto = null;
        _photoFileName = null;
        _notesController.clear();
      });

      await _loadReports();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report submitted! Status: Pending CDRRMO review.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Submit failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  (String label, Color fgColor, Color bgColor, IconData icon) _statusBadgeStyle(String status) {
    switch (status) {
      case 'verified':
      case 'approved':
        return (
          'APPROVED BY CDRRMO',
          const Color(0xFF065F46),
          const Color(0xFFD1FAE5),
          Icons.verified,
        );
      case 'rejected':
        return (
          'REJECTED',
          const Color(0xFF991B1B),
          const Color(0xFFFEE2E2),
          Icons.cancel_outlined,
        );
      default:
        return (
          'PENDING REVIEW',
          _deepOcean,
          _iceSurface,
          Icons.hourglass_top,
        );
    }
  }

  String _formatTimestamp(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadReports,
        color: _vibrantBlue,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _vibrantBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.report_problem,
                      color: _vibrantBlue,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Resident Flood Report',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: _deepOcean,
                          ),
                        ),
                        Text(
                          'Baliwag City • Live Supabase & CDRRMO Review',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Submission Form
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _iceBorder),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '1. Baliwag Barangay',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedBarangay,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: _iceSurface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _iceBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _iceBorder),
                        ),
                      ),
                      items: _baliwagBarangays
                          .map(
                            (b) => DropdownMenuItem(
                              value: b,
                              child: Text(
                                b,
                                style: const TextStyle(fontSize: 14, color: _textDark),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() => _selectedBarangay = val);
                              }
                            },
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      '2. Estimated Flood Depth',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _depthPresets.keys.map((label) {
                        final selected = _selectedDepthKey == label;
                        return ChoiceChip(
                          label: Text(label),
                          selected: selected,
                          onSelected: _isSubmitting
                              ? null
                              : (_) => setState(() => _selectedDepthKey = label),
                          selectedColor: _vibrantBlue,
                          backgroundColor: _iceSurface,
                          side: BorderSide(
                            color: selected ? _vibrantBlue : _iceBorder,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: selected ? Colors.white : _deepOcean,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      '3. Take or Upload Photo',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (_isPickingPhoto || _isSubmitting)
                                ? null
                                : () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined, size: 18),
                            label: const Text('Take Photo'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _deepOcean,
                              backgroundColor: _iceSurface,
                              side: const BorderSide(color: _iceBorder),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (_isPickingPhoto || _isSubmitting)
                                ? null
                                : () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: const Text('Upload Photo'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _deepOcean,
                              backgroundColor: _iceSurface,
                              side: const BorderSide(color: _iceBorder),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (_selectedPhoto != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _iceSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _skyFocus),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                _selectedPhoto!,
                                height: 180,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(Icons.check_circle, color: _vibrantBlue, size: 18),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _photoFileName ?? 'Selected image',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: _deepOcean,
                                    ),
                                  ),
                                ),
                                if (!_isSubmitting)
                                  TextButton(
                                    onPressed: _clearSelectedPhoto,
                                    child: const Text('Remove'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    const Text(
                      '4. Notes & Road Details',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _notesController,
                      enabled: !_isSubmitting,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 14, color: _textDark),
                      decoration: InputDecoration(
                        hintText: 'Describe street landmarks, blocked lanes, or water rise...',
                        hintStyle: const TextStyle(fontSize: 13.5, color: _textMuted),
                        filled: true,
                        fillColor: _iceSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _iceBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _iceBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSubmitting ? null : _submitReport,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          _isSubmitting ? 'Uploading & Submitting...' : 'Submit Report',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _vibrantBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Resident's Submitted Reports & CDRRMO Review Status
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'My Reports & CDRRMO Status',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _deepOcean,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isLoadingReports ? null : _loadReports,
                    icon: const Icon(Icons.refresh, color: _vibrantBlue),
                    tooltip: 'Refresh review status',
                  ),
                ],
              ),
              const SizedBox(height: 6),

              if (_isLoadingReports)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator(color: _vibrantBlue)),
                )
              else if (_loadError != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _iceBorder),
                  ),
                  child: Text(
                    _loadError!,
                    style: const TextStyle(fontSize: 13.5, color: _textMuted),
                  ),
                )
              else if (_myReports.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _iceBorder),
                  ),
                  child: const Text(
                    'No reports submitted yet. Submit a report above to track CDRRMO approval or rejection.',
                    style: TextStyle(fontSize: 13.5, color: _textMuted),
                  ),
                )
              else
                ..._myReports.map((report) {
                  final badge = _statusBadgeStyle(report.status);
                  final depthText = report.waterLevelM != null
                      ? '${report.severity} (~${report.waterLevelM!.toStringAsFixed(2)} m)'
                      : report.severity;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _iceBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Barangay ${report.barangay}',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: _deepOcean,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badge.$3,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(badge.$4, size: 13, color: badge.$2),
                                  const SizedBox(width: 4),
                                  Text(
                                    badge.$1,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: badge.$2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.water_drop, size: 15, color: _vibrantBlue),
                            const SizedBox(width: 4),
                            Text(
                              depthText,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _vibrantBlue,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _formatTimestamp(report.createdAt),
                              style: const TextStyle(fontSize: 12, color: _textMuted),
                            ),
                          ],
                        ),
                        if (report.photoUrl != null && report.photoUrl!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              report.photoUrl!,
                              height: 140,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 70,
                                color: _iceSurface,
                                alignment: Alignment.center,
                                child: const Text(
                                  'Photo attached (preview unavailable)',
                                  style: TextStyle(fontSize: 12, color: _textMuted),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (report.description.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            report.description,
                            style: const TextStyle(fontSize: 13, color: _textDark),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}