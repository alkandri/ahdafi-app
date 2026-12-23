import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/goal_models.dart';

class StorageBackupService {
  static const String _primaryStorageKey = 'ahdafi_local_db_v1';
  static const String _mirrorStorageKey = 'ahdafi_local_db_mirror_v1';

  /// Loads 100% local on-device user data. If none exists, returns a completely clean
  /// fresh state for a new user so no personal goals are ever exposed to others.
  Future<AppDatabasePayload> loadDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    final raw =
        prefs.getString(_primaryStorageKey) ?? prefs.getString(_mirrorStorageKey);
    if (raw == null || raw.trim().isEmpty) {
      return AppDatabasePayload.freshForNewUser();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return AppDatabasePayload.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Fall back to mirror key if primary had any parse error
      final mirrorRaw = prefs.getString(_mirrorStorageKey);
      if (mirrorRaw != null && mirrorRaw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(mirrorRaw);
          if (decoded is Map) {
            return AppDatabasePayload.fromJson(
                Map<String, dynamic>.from(decoded));
          }
        } catch (_) {}
      }
    }
    return AppDatabasePayload.freshForNewUser();
  }

  /// Saves immediately to local device storage (with automatic safety mirror).
  Future<void> saveDatabase(AppDatabasePayload db) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(db.toJson());
    await prefs.setString(_primaryStorageKey, encoded);
    await prefs.setString(_mirrorStorageKey, encoded);
  }

  /// Exports full multi-year JSON backup file and opens system Share sheet
  /// (Google Drive, iCloud Drive, WhatsApp, Email, Save to Files, or browser download).
  Future<void> exportAndShareBackup(AppDatabasePayload db) async {
    db.lastBackupAtIso = DateTime.now().toIso8601String();
    await saveDatabase(db);

    final jsonStr = db.toPrettyJsonString();
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    final dateStamp = DateTime.now().toIso8601String().split('T').first;
    final fileName = 'ahdafi_backup_${db.activeYear}_$dateStamp.json';

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/json',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        subject: 'نسخة احتياطية - أهدافي السنوية (${db.activeYear})',
        text: 'ملف النسخة الاحتياطية لتطبيق أهدافي السنوية ($dateStamp)',
        downloadFallbackEnabled: true,
      ),
    );
  }

  /// Lets the user pick a `.json` backup file from their phone/Drive/iCloud/WhatsApp
  /// and restores all years, categories, goals, notes, and reminders.
  Future<AppDatabasePayload?> pickAndRestoreBackupFile() async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'اختر ملف النسخة الاحتياطية (.json)',
      type: FileType.custom,
      allowedExtensions: ['json', 'txt'],
    );
    if (picked.isEmpty) return null;

    final bytes = await picked.first.readAsBytes();
    final content = utf8.decode(bytes, allowMalformed: true);
    return parseAndValidateBackupJson(content);
  }

  /// Validates and parses a JSON backup string (from file or clipboard paste).
  AppDatabasePayload parseAndValidateBackupJson(String jsonContent) {
    final decoded = jsonDecode(jsonContent.trim());
    if (decoded is! Map) {
      throw const FormatException('صيغة ملف النسخة الاحتياطية غير صحيحة');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (!map.containsKey('years')) {
      throw const FormatException(
          'الملف المختار لا يحتوي على بيانات أهداف صالحة');
    }
    final restored = AppDatabasePayload.fromJson(map);
    restored.onboardingCompleted = true;
    return restored;
  }

  /// Generates an authentic `.xlsx` Excel spreadsheet matching the user's annual table layout!
  Future<void> exportAndShareExcel(
    YearPlan yearPlan, {
    required bool capAt100,
  }) async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final sheetName = 'أهداف_${yearPlan.year}';
    excel.rename(defaultSheet, sheetName);
    final sheet = excel[sheetName];

    sheet.appendRow([
      TextCellValue('المجال'),
      TextCellValue('الهدف'),
      TextCellValue('اللي واصل له (الحالي)'),
      TextCellValue('المطلوب'),
      TextCellValue('نسبة الهدف'),
      TextCellValue('نسبة المجال'),
      TextCellValue('المعدل السنوي العام'),
      TextCellValue('ملاحظات'),
    ]);

    final annualPct =
        '${yearPlan.annualPercentage(capAt100: capAt100).toStringAsFixed(1)}%';
    bool wroteAnnualCell = false;

    for (final cat in yearPlan.categories) {
      final catPct =
          '${cat.categoryPercentage(capAt100: capAt100).toStringAsFixed(1)}%';
      if (cat.goals.isEmpty) {
        sheet.appendRow([
          TextCellValue(cat.name),
          TextCellValue('—'),
          DoubleCellValue(0),
          DoubleCellValue(0),
          TextCellValue('0%'),
          TextCellValue('0%'),
          TextCellValue(wroteAnnualCell ? '' : annualPct),
          TextCellValue(''),
        ]);
        wroteAnnualCell = true;
        continue;
      }

      for (int i = 0; i < cat.goals.length; i++) {
        final g = cat.goals[i];
        final gPct =
            '${g.effectivePercentage(capAt100: capAt100).toStringAsFixed(1)}%';
        sheet.appendRow([
          TextCellValue(i == 0 ? cat.name : ''),
          TextCellValue(g.title),
          DoubleCellValue(g.current),
          DoubleCellValue(g.target),
          TextCellValue(gPct),
          TextCellValue(i == 0 ? catPct : ''),
          TextCellValue(wroteAnnualCell ? '' : annualPct),
          TextCellValue(g.note),
        ]);
        wroteAnnualCell = true;
      }
    }

    final encodedBytes = excel.encode();
    if (encodedBytes == null) return;

    final fileName = 'ahdafi_${yearPlan.year}.xlsx';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(encodedBytes),
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        subject: 'جدول أهداف سنة ${yearPlan.year}',
        downloadFallbackEnabled: true,
      ),
    );
  }

  /// Shares the rendered Year Summary PNG card so the user can save it to Photos / share it.
  Future<void> shareSummaryCardPng(Uint8List pngBytes, String year) async {
    final fileName = 'ahdafi_summary_$year.png';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            pngBytes,
            mimeType: 'image/png',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        subject: 'حصاد أهداف سنة $year',
        downloadFallbackEnabled: true,
      ),
    );
  }
}
