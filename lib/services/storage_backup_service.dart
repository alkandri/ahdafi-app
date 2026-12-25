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
  static const String _failedAttemptsKey = 'ahdafi_pin_failed_attempts_v1';
  static const String _lockoutUntilMsKey = 'ahdafi_pin_lockout_until_ms_v1';
  static const String _securityAuditLogKey = 'ahdafi_sec_audit_events_v1';

  /// Maximum allowed backup JSON size (5 MB) to prevent memory exhaustion DoS.
  static const int maxBackupBytes = 5 * 1024 * 1024;

  static final RegExp _formulaPrefixRegex = RegExp(r'^[=+\-@\t\r]');

  /// Loads 100% local on-device user data. If none exists, returns a completely clean
  /// fresh state for a new user so no personal goals are ever exposed to others.
  Future<AppDatabasePayload> loadDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_primaryStorageKey) ??
        prefs.getString(_mirrorStorageKey);
    if (raw == null || raw.trim().isEmpty) {
      return AppDatabasePayload.freshForNewUser();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final loaded =
            AppDatabasePayload.fromJson(Map<String, dynamic>.from(decoded));
        // Persist immediately if a legacy plaintext pinCode was migrated to PBKDF2 hash
        if (decoded.containsKey('pinCode') &&
            (decoded['pinCode']?.toString().isNotEmpty ?? false)) {
          await saveDatabase(loaded);
        }
        return loaded;
      }
    } catch (_) {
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
  /// Local auth secrets (`pinHash`, `pinSalt`) are kept ONLY on-device.
  Future<void> saveDatabase(AppDatabasePayload db) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(db.toJson(includeLocalAuthSecrets: true));
    await prefs.setString(_primaryStorageKey, encoded);
    await prefs.setString(_mirrorStorageKey, encoded);
  }

  /// Reads persisted PIN brute-force protection state.
  Future<({int failedAttempts, int lockoutUntilMs})> loadPinLockoutState() async {
    final prefs = await SharedPreferences.getInstance();
    final attempts = prefs.getInt(_failedAttemptsKey) ?? 0;
    final untilMs = prefs.getInt(_lockoutUntilMsKey) ?? 0;
    return (failedAttempts: attempts, lockoutUntilMs: untilMs);
  }

  /// Updates persisted PIN brute-force protection state and records non-sensitive security log.
  Future<void> savePinLockoutState({
    required int failedAttempts,
    required int lockoutUntilMs,
    String? securityEventCode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_failedAttemptsKey, failedAttempts);
    await prefs.setInt(_lockoutUntilMsKey, lockoutUntilMs);
    if (securityEventCode != null) {
      await recordSecurityEvent(securityEventCode);
    }
  }

  /// Appends a non-sensitive timestamped security event (capped at 30 entries, never logs PINs or goal data).
  Future<void> recordSecurityEvent(String eventCode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getStringList(_securityAuditLogKey) ?? <String>[];
      final entry = '${DateTime.now().toUtc().toIso8601String()}|$eventCode';
      final updated = <String>[...existing, entry];
      if (updated.length > 30) {
        updated.removeRange(0, updated.length - 30);
      }
      await prefs.setStringList(_securityAuditLogKey, updated);
    } catch (_) {}
  }

  /// Exports full multi-year JSON backup file (excluding local PIN hash/salt) and opens system Share sheet.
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

  /// Picks and validates a `.json` backup file (enforcing 5 MB max size, valid UTF-8, and JSON schema).
  Future<AppDatabasePayload?> pickAndRestoreBackupFile() async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'اختر ملف النسخة الاحتياطية (.json)',
      type: FileType.custom,
      allowedExtensions: ['json', 'txt'],
    );
    if (picked.isEmpty) return null;

    final file = picked.first;
    final fileLen = await file.length();
    if (fileLen != null && fileLen > maxBackupBytes) {
      await recordSecurityEvent('BACKUP_REJECTED_OVERSIZE');
      throw const FormatException(
        'حجم الملف كبير جداً (الحد الأقصى المسموح 5 ميغابايت)',
      );
    }

    final bytes = await file.readAsBytes();
    if (bytes.length > maxBackupBytes) {
      await recordSecurityEvent('BACKUP_REJECTED_OVERSIZE');
      throw const FormatException(
        'حجم الملف كبير جداً (الحد الأقصى المسموح 5 ميغابايت)',
      );
    }

    late final String content;
    try {
      content = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      await recordSecurityEvent('BACKUP_REJECTED_INVALID_UTF8');
      throw const FormatException('الملف المختار ليس ملف نصي JSON صالح');
    }

    return parseAndValidateBackupJson(content);
  }

  /// Validates and parses a JSON backup string (from file or clipboard paste).
  AppDatabasePayload parseAndValidateBackupJson(String jsonContent) {
    if (jsonContent.length > maxBackupBytes) {
      throw const FormatException(
        'حجم البيانات يتجاوز الحد المسموح (5 ميغابايت)',
      );
    }
    final trimmed = jsonContent.trim();
    if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) {
      throw const FormatException('صيغة ملف النسخة الاحتياطية غير صحيحة');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw const FormatException('صيغة كود النسخة الاحتياطية غير صالحة');
    }

    if (decoded is! Map) {
      throw const FormatException('صيغة ملف النسخة الاحتياطية غير صحيحة');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['years'] is! List) {
      throw const FormatException(
        'الملف المختار لا يحتوي على بيانات أهداف صالحة',
      );
    }
    // Never import external lock credentials over local device authentication
    map.remove('pinCode');
    map.remove('pinHash');
    map.remove('pinSalt');
    map['biometricLockEnabled'] = false;

    final restored = AppDatabasePayload.fromJson(map);
    restored.onboardingCompleted = true;
    return restored;
  }

  /// Neutralizes leading spreadsheet formula characters (`=`, `+`, `-`, `@`) to prevent CSV/Excel Formula Injection.
  static String sanitizeSpreadsheetCell(String input) {
    final trimmedLeft = input.trimLeft();
    if (trimmedLeft.isEmpty) return input;
    if (_formulaPrefixRegex.hasMatch(trimmedLeft)) {
      return ' $input';
    }
    return input;
  }

  /// Generates an authentic `.xlsx` Excel spreadsheet with Formula Injection protection.
  Future<void> exportAndShareExcel(
    YearPlan yearPlan, {
    required bool capAt100,
  }) async {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    final safeYear = yearPlan.year.replaceAll(RegExp(r'[^\dA-Za-z_-]'), '');
    final sheetName = 'أهداف_${safeYear.isEmpty ? 'السنة' : safeYear}';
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
      final safeCatName = sanitizeSpreadsheetCell(cat.name);
      final catPct =
          '${cat.categoryPercentage(capAt100: capAt100).toStringAsFixed(1)}%';
      if (cat.goals.isEmpty) {
        sheet.appendRow([
          TextCellValue(safeCatName),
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
          TextCellValue(i == 0 ? safeCatName : ''),
          TextCellValue(sanitizeSpreadsheetCell(g.title)),
          DoubleCellValue(g.current),
          DoubleCellValue(g.target),
          TextCellValue(gPct),
          TextCellValue(i == 0 ? catPct : ''),
          TextCellValue(wroteAnnualCell ? '' : annualPct),
          TextCellValue(sanitizeSpreadsheetCell(g.note)),
        ]);
        wroteAnnualCell = true;
      }
    }

    final encodedBytes = excel.encode();
    if (encodedBytes == null) return;

    final fileName = 'ahdafi_${safeYear.isEmpty ? 'annual' : safeYear}.xlsx';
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
    final safeYear = year.replaceAll(RegExp(r'[^\dA-Za-z_-]'), '');
    final fileName = 'ahdafi_summary_${safeYear.isEmpty ? 'year' : safeYear}.png';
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
