import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReportService {
  ReportService(this._client);

  final SupabaseClient _client;

  Future<void> submitFloodReport({
    required String barangay,
    required String severity,
    double? waterLevelM,
    String? description,
    double? latitude,
    double? longitude,
    File? photoFile,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('You must be signed in to submit a report.');
    }

    String? photoUrl;

    if (photoFile != null) {
      final fileExt = photoFile.path.split('.').last.toLowerCase();
      final safeExt = fileExt.isEmpty ? 'jpg' : fileExt;
      final storagePath =
          'reports/${user.id}/${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await _client.storage.from('flood-reports').upload(
            storagePath,
            photoFile,
            fileOptions: const FileOptions(upsert: false),
          );

      // If 'flood-reports' is private, use createSignedUrl; if public, getPublicUrl works
      photoUrl = await _client.storage
          .from('flood-reports')
          .createSignedUrl(storagePath, 60 * 60 * 24 * 7); // 7-day signed URL
    }

    await _client.from('reports').insert({
      'user_id': user.id,
      'barangay': barangay,
      'severity': severity,
      'water_level_m': waterLevelM,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'photo_url': photoUrl,
      'status': 'pending',
    });
  }
}