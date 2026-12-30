import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/goal_models.dart';
import '../services/home_widget_service.dart';
import '../services/pdf_report_service.dart';
import '../services/storage_backup_service.dart';
import '../services/year_wrapped_service.dart';
import '../utils/app_snackbar.dart';
import '../utils/app_strings.dart';
import '../utils/pin_security.dart';
import '../utils/smart_motto_generator.dart';
import '../utils/stitch_theme.dart';

class SettingsBackupScreen extends StatefulWidget {
  final AppDatabasePayload db;
  final StorageBackupService storageService;
  final VoidCallback onSettingsChanged;
  final Future<void> Function() onRestoreFromFile;
  final Future<void> Function(String jsonText) onRestoreFromText;
  final Future<void> Function(String newYear, bool copyCurrentCategories)
      onCreateNewYear;
  final VoidCallback onReopenOnboardingGuide;
  final VoidCallback? onOpenQuickReview;
  final VoidCallback? onOpenMottoEditor;

  const SettingsBackupScreen({
    super.key,
    required this.db,
    required this.storageService,
    required this.onSettingsChanged,
    required this.onRestoreFromFile,
    required this.onRestoreFromText,
    required this.onCreateNewYear,
    required this.onReopenOnboardingGuide,
    this.onOpenQuickReview,
    this.onOpenMottoEditor,
  });

  @override
  State<SettingsBackupScreen> createState() => _SettingsBackupScreenState();
}

class _SettingsBackupScreenState extends State<SettingsBackupScreen> {
  String _formatBackupDate(String? iso) {
    if (iso == null || iso.isEmpty) {
      return tr('لم يتم حفظ نسخة خارجية بعد', 'No external backup saved yet');
    }
    final dt = DateTime.tryParse(iso);
    if (dt == null) return tr('محفوظة', 'Saved');
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

  bool _needsBackupReminder(String? iso) {
    if (iso == null || iso.isEmpty) return true;
    final dt = DateTime.tryParse(iso);
    if (dt == null) return true;
    return DateTime.now().difference(dt).inDays >= 30;
  }

  void _showPinSetupDialog() {
    final pinCtrl = TextEditingController();
    String? pinError;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            tr(
              'رمز PIN الاحتياطي (4 إلى 6 أرقام)',
              'Backup PIN Code (4 to 6 digits)',
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  'يُحفظ الرمز مشفراً باتجاه واحد (PBKDF2-SHA256) على جهازك فقط لفتح التطبيق مع البصمة:',
                  'Stored one-way hashed (PBKDF2-SHA256) locally on your device for unlocking alongside biometrics:',
                ),
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                maxLength: 6,
                keyboardType: TextInputType.number,
                obscureText: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: tr('أدخل 4 إلى 6 أرقام', 'Enter 4 to 6 digits'),
                  errorText: pinError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                final pin = pinCtrl.text.trim();
                if (!PinSecurityHelper.isValidPinFormat(pin)) {
                  setDialogState(() {
                    pinError = tr(
                      'يجب إدخال رمز مكوّن من 4 إلى 6 أرقام',
                      'Please enter a 4 to 6 digit numeric PIN',
                    );
                  });
                  return;
                }
                setState(() {
                  widget.db.setPin(pin);
                  widget.db.biometricLockEnabled = true;
                });
                widget.onSettingsChanged();
                Navigator.pop(ctx);
              },
              child: Text(tr('تفعيل القفل', 'Enable Lock')),
            ),
          ],
        ),
      ),
    );
  }

  void _showTextBackupDialog() {
    final jsonStr = widget.db.toPrettyJsonString();
    final pasteCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 18,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(
                  'النسخ والاستعادة السريعة بالنص',
                  'Quick Copy & Paste JSON Backup',
                ),
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'يمكنك نسخ كود أهدافك والاحتفاظ به في الملاحظات أو إرساله لنفسك بالواتساب، أو لصق كود سابق لاستعادته فوراً:',
                  'Copy your goals JSON code to save in Notes/Messages, or paste a previous backup code below to restore:',
                ),
                style: const TextStyle(fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonStr));
                  widget.db.markBackupSaved();
                  widget.onSettingsChanged();
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                  if (mounted) {
                    showAppSnackBar(
                      context,
                      message: tr(
                        'تم نسخ كود النسخة الاحتياطية للحافظة بنجاح 📋',
                        'Backup JSON code copied to clipboard 📋',
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
                label: Text(
                  tr(
                    'نسخ بياناتي الحالية للحافظة',
                    'Copy Current Data to Clipboard',
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 10),
              TextField(
                controller: pasteCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: tr('استعادة من كود منسوخ', 'Restore from Copied Code'),
                  hintText: tr(
                    'الصق كود النسخة الاحتياطية هنا...',
                    'Paste your backup JSON code here...',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final txt = pasteCtrl.text.trim();
                  if (txt.isEmpty) return;
                  Navigator.pop(ctx);
                  await widget.onRestoreFromText(txt);
                },
                icon: const Icon(Icons.download_done_rounded),
                label: Text(
                  tr(
                    'استعادة البيانات من الكود الملصوق',
                    'Restore Data from Pasted Code',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStartNewYearDialog() {
    final nextYr =
        ((int.tryParse(widget.db.activeYear) ?? DateTime.now().year) + 1)
            .toString();
    final yrCtrl = TextEditingController(text: nextYr);
    bool copyCategoriesAndGoals = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(tr('بدء سنة جديدة 📅', 'Start a New Year 📅')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: yrCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('السنة الجديدة', 'New Year'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tr(
                    'نسخ مجالات وأهداف السنة الحالية مع تصفير الأرقام',
                    'Copy current categories & goals with progress reset to zero',
                  ),
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  tr(
                    'تبقى سنتك القديمة محفوظة في الأرشيف للمقارنة',
                    'Your previous year stays archived safely for comparison',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: copyCategoriesAndGoals,
                onChanged: (v) =>
                    setModalState(() => copyCategoriesAndGoals = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                final yr = yrCtrl.text.trim();
                if (yr.isEmpty) return;
                Navigator.pop(ctx);
                await widget.onCreateNewYear(yr, copyCategoriesAndGoals);
              },
              child: Text(tr('إنشاء السنة', 'Create Year')),
            ),
          ],
        ),
      ),
    );
  }

  void _showYearWrappedCardDialog() {
    YearWrappedService.showYearWrappedSheet(context, widget.db);
  }

  Widget _buildLanguageOptionChip({
    required StitchPalette palette,
    required String code,
    required String label,
    required String sublabel,
  }) {
    final active = widget.db.languageCode == code;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (widget.db.languageCode == code) return;
          setState(() {
            widget.db.languageCode = code;
            AppLang.setCode(code);
          });
          widget.onSettingsChanged();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
          decoration: BoxDecoration(
            color: active ? palette.primarySoft : palette.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? palette.primary : palette.border,
              width: active ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 17,
                color: active ? palette.primary : palette.muted,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: active ? palette.primary : palette.text,
                      ),
                    ),
                    Text(
                      sublabel,
                      style: TextStyle(
                        fontSize: 10.8,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = StitchPalette.of(context);
    final warnBackup = _needsBackupReminder(widget.db.lastBackupAtIso);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // 0. APP LANGUAGE SELECTOR CARD (Arabic / English user choice)
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: palette.border),
            boxShadow: palette.subtleShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.language_rounded, color: palette.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('لغة التطبيق / App Language', 'App Language / لغة التطبيق'),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildLanguageOptionChip(
                    palette: palette,
                    code: 'ar',
                    label: 'العربية',
                    sublabel: 'من اليمين لليسار (RTL)',
                  ),
                  const SizedBox(width: 10),
                  _buildLanguageOptionChip(
                    palette: palette,
                    code: 'en',
                    label: 'English',
                    sublabel: 'Left to Right (LTR)',
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 1. BACKUP & RESTORE CARD (Top priority so goals are never lost if phone breaks!)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.36),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: warnBackup
                  ? Colors.amber.withValues(alpha: 0.5)
                  : const Color(0xFF0D9488).withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.cloud_upload_rounded,
                      color: Color(0xFF14B8A6)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        'النسخ الاحتياطي والاستعادة (Backup)',
                        'Local Backup & Restore',
                      ),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr(
                  'احفظ نسخة خارجية على (Google Drive أو iCloud أو الواتساب لنفسك) حتى لا تضيع أهدافك أبداً لو تعطل الجهاز:',
                  'Save an external backup file (to Google Drive, iCloud, or your files) so your annual goals are never lost:',
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'آخر نسخة احتياطية: ${_formatBackupDate(widget.db.lastBackupAtIso)}',
                  'Last backup: ${_formatBackupDate(widget.db.lastBackupAtIso)}',
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: warnBackup ? Colors.amber : const Color(0xFF10B981),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () async {
                  await widget.storageService.exportAndShareBackup(widget.db);
                  setState(() {});
                },
                icon: const Icon(Icons.save_alt_rounded, size: 19),
                label: Text(
                  tr(
                    'حفظ ومشاركة نسخة احتياطية (.json)',
                    'Export & Share Backup (.json)',
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: widget.onRestoreFromFile,
                icon: const Icon(Icons.restore_page_rounded, size: 19),
                label: Text(
                  tr(
                    'استعادة أهدافي من ملف نسخة احتياطية',
                    'Restore Goals from Backup File',
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              TextButton(
                onPressed: _showTextBackupDialog,
                child: Text(
                  tr(
                    'نسخ أو لصق كود النسخة الاحتياطية كنص سريع',
                    'Copy or Paste Backup JSON Code',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 2. YEARS, EXCEL EXPORT & YEAR WRAPPED CARD
        Material(
          color: theme.colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.32),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (widget.onOpenQuickReview != null) ...[
                ListTile(
                  leading: const Icon(Icons.bolt_rounded,
                      color: Color(0xFFF97316)),
                  title: Text(
                    tr(
                      'الجرد الشهري السريع للأهداف بدقيقة',
                      '1-Minute Quick Goals Check-In',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    tr(
                      'مراجعة وتحديث جميع أهدافك ورا بعض بشاشة واحدة',
                      'Review and update all your active goals sequentially',
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: widget.onOpenQuickReview,
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.calendar_month_rounded,
                    color: Color(0xFF38BDF8)),
                title: Text(
                  tr(
                    'بدء سنة جديدة (نسخ الأهداف وتصفير الأرقام)',
                    'Start New Year (Clone Goals & Reset Progress)',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _showStartNewYearDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.table_chart_rounded,
                    color: Color(0xFF10B981)),
                title: Text(
                  tr(
                    'تصدير جدول سنة ${widget.db.activeYear} كملف Excel',
                    'Export ${widget.db.activeYear} Plan as Excel (.xlsx)',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => widget.storageService.exportAndShareExcel(
                  widget.db.currentYearPlan,
                  capAt100: widget.db.capAt100,
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded,
                    color: Color(0xFFF43F5E)),
                title: Text(
                  tr(
                    'تصدير التقرير السنوي لسنة ${widget.db.activeYear} كملف PDF',
                    'Export ${widget.db.activeYear} Annual Report as PDF',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: Text(
                  tr(
                    'تقرير رسمي ملون يشمل الدائرة وترتيب المجالات وجدول الأهداف',
                    'Colored summary report with progress ring, rankings & goals table',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  try {
                    await PdfReportService.exportAndShareAnnualPdf(
                      widget.db.currentYearPlan,
                      capAt100: widget.db.capAt100,
                    );
                  } catch (_) {
                    if (context.mounted) {
                      showAppSnackBar(
                        context,
                        message: tr(
                          'تعذر تصدير ملف التقرير حالياً، يرجى المحاولة مرة أخرى',
                          'Could not export PDF report right now — please try again',
                        ),
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded,
                    color: Color(0xFFEAB308)),
                title: Text(
                  tr(
                    'بطاقة "حصاد السنة" كصورة للذكرى',
                    'Shareable "Year Wrapped" Summary Image',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _showYearWrappedCardDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.widgets_rounded,
                    color: Color(0xFF14B8A6)),
                title: Text(
                  tr(
                    'إضافة ويدجت الدائرة للشاشة الرئيسية (4 مقاسات)',
                    'Add Home Screen Progress Widget (4 Sizes)',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: Text(
                  tr(
                    'اختر المقاس المناسب لشاشتك: 1×1، 2×1، 4×1، أو 4×2 الكامل',
                    'Choose 1×1, 2×1, 4×1, or full 4×2 home screen widget',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.add_to_home_screen_rounded),
                onTap: () => _showWidgetSizePickerSheet(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.watch_rounded,
                    color: Color(0xFF38BDF8)),
                title: Text(
                  tr(
                    'مزامنة الساعة الذكية (Pixel Watch & Samsung)',
                    'Smartwatch Sync (Pixel Watch & Samsung Wear OS)',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: Text(
                  tr(
                    'ويدجت الدائرة + ويدجت المجالات + دائرة عقارب الساعة + تحديث من المعصم',
                    '2 Watch Tiles + Watch Face Complication + wrist goal updates',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.sync_rounded),
                onTap: () => _showSmartWatchSyncSheet(context),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 2.5 STITCH DESIGN SYSTEM THEME SELECTOR CARD
        Builder(
          builder: (ctx) {
            final palette = StitchPalette.of(ctx);
            final currentPreset =
                StitchThemeCatalog.normalize(widget.db.themePreset);
            return Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: palette.border),
                boxShadow: palette.subtleShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.palette_outlined,
                        color: palette.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(
                            'نمط التصميم والألوان (Stitch Themes)',
                            'Design & Color Themes (Stitch)',
                          ),
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: palette.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final opt in StitchThemeCatalog.options)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() => widget.db.themePreset = opt.id);
                          widget.onSettingsChanged();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: currentPreset == opt.id
                                ? opt.primary.withValues(alpha: 0.11)
                                : palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: currentPreset == opt.id
                                  ? opt.primary
                                  : palette.border,
                              width: currentPreset == opt.id ? 1.7 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: opt.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: opt.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      opt.title,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.8,
                                        color: palette.text,
                                      ),
                                    ),
                                    Text(
                                      opt.subtitle,
                                      style: TextStyle(
                                        fontSize: 11.2,
                                        color: palette.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                currentPreset == opt.id
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: currentPreset == opt.id
                                    ? opt.primary
                                    : palette.muted,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 14),

        // 3. PRIVACY, CALCULATION & DISPLAY PREFERENCES
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: StitchPalette.of(context).border),
            boxShadow: StitchPalette.of(context).subtleShadow,
          ),
          child: Material(
            color: StitchPalette.of(context).surface,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(
                    tr(
                      'قفل التطبيق بالبصمة / FaceID',
                      'App Biometric / FaceID Lock',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    tr(
                      'حماية خصوصية أهدافك الشخصية والمالية',
                      'Protect your personal and financial goals locally',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: widget.db.biometricLockEnabled,
                  onChanged: (val) {
                    if (val) {
                      _showPinSetupDialog();
                    } else {
                      setState(() => widget.db.biometricLockEnabled = false);
                      widget.onSettingsChanged();
                    }
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(
                    tr(
                      'منع تصوير الشاشة (حماية إضافية)',
                      'Block Screenshots (Extra Privacy)',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    tr(
                      'مغلق افتراضياً لتتمكن من تصوير شاشتك ومشاركة إنجازك بحرية',
                      'Off by default so you can freely take screenshots when unlocked',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: widget.db.preventScreenshots,
                  onChanged: (val) {
                    setState(() => widget.db.preventScreenshots = val);
                    widget.onSettingsChanged();
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(
                    tr(
                      'إخفاء الأرقام والمبالغ الخاصة',
                      'Hide Private Amounts & Weights',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    tr(
                      'يخفي المبالغ والأوزان والملاحظات (••••) ويبقي النسب المئوية ظاهرة',
                      'Masks raw money, weights, and notes (••••) while keeping % visible',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: widget.db.privacyHideNumbers,
                  onChanged: (val) {
                    HapticFeedback.lightImpact();
                    setState(() => widget.db.privacyHideNumbers = val);
                    widget.onSettingsChanged();
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(
                    tr(
                      'وضع سقف 100% للهدف الواحد',
                      'Cap Individual Goal at 100%',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    tr(
                      'حتى لا يغطي الفائض (+100%) في مجال على نقص مجال آخر',
                      'Prevents overachievement (>100%) in one goal from masking lag in others',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: widget.db.capAt100,
                  onChanged: (val) {
                    setState(() => widget.db.capAt100 = val);
                    widget.onSettingsChanged();
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(
                    tr('المظهر الداكن (Dark Mode)', 'Dark Mode'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  value: widget.db.darkMode,
                  onChanged: (val) {
                    setState(() => widget.db.darkMode = val);
                    widget.onSettingsChanged();
                  },
                ),
                if (widget.onOpenMottoEditor != null) ...[
                  const Divider(height: 1),
                  Builder(
                    builder: (_) {
                      final plan = widget.db.currentYearPlan;
                      final motto =
                          SmartMottoGenerator.resolveActiveMotto(plan);
                      final sub = plan.mottoDisabled
                          ? tr(
                              'مخفي حالياً — اضغط لتفعيله أو اختيار شعار مقترح من أهدافك',
                              'Currently hidden — tap to enable or pick a goal-based motto',
                            )
                          : (motto.isNotEmpty
                              ? '❝ $motto ❞'
                              : tr(
                                  'يُقترح تلقائياً من أهدافك — اضغط للتخصيص أو الإخفاء',
                                  'Auto-suggested from your goals — tap to customize or hide',
                                ));
                      return ListTile(
                        leading: Icon(
                          Icons.auto_awesome_rounded,
                          color: StitchPalette.of(context).primary,
                        ),
                        title: Text(
                          tr(
                            'شعار / نية السنة الذكي (${plan.year})',
                            'Smart Annual Motto (${plan.year})',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          sub,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.edit_outlined, size: 18),
                        onTap: widget.onOpenMottoEditor,
                      );
                    },
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.help_outline_rounded),
                  title: Text(
                    tr(
                      'إعادة عرض معالج البداية (خطوة بخطوة)',
                      'Reopen Step-by-Step Setup Guide',
                    ),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  onTap: widget.onReopenOnboardingGuide,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),

        // 4. DEVELOPER CONTACT & APP INFO CARD
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: StitchPalette.of(context).surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: StitchPalette.of(context).border),
            boxShadow: StitchPalette.of(context).subtleShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('تواصل مع المطور', 'Contact Developer'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                  Text(
                    tr('الإصدار 2.0.0', 'Version 2.0.0'),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final opened = await HomeWidgetService.openDeveloperEmail();
                  if (!opened) {
                    await Clipboard.setData(
                      const ClipboardData(text: 'alkandri13@gmail.com'),
                    );
                    if (context.mounted) {
                      showAppSnackBar(
                        context,
                        message: tr(
                          'تم نسخ إيميل المطور: alkandri13@gmail.com 📧',
                          'Developer email copied: alkandri13@gmail.com 📧',
                        ),
                      );
                    }
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.email_outlined,
                        color: Color(0xFF14B8A6),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            'alkandri13@gmail.com',
                            textAlign:
                                AppLang.isEn ? TextAlign.left : TextAlign.right,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('نسخ الإيميل', 'Copy Email'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: 'alkandri13@gmail.com'),
                          );
                          if (context.mounted) {
                            showAppSnackBar(
                              context,
                              message: tr(
                                'تم نسخ الإيميل: alkandri13@gmail.com 📋',
                                'Email copied: alkandri13@gmail.com 📋',
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showWidgetSizePickerSheet(BuildContext parentContext) {
    final options = <({
      String size,
      String title,
      String subtitle,
      IconData icon,
    })>[
      (
        size: '1x1',
        title: tr('دائرة مصغّرة (1×1)', 'Mini Ring (1×1)'),
        subtitle: tr(
          'بحجم أيقونة واحدة — تعرض الدائرة ونسبتك السنوية فقط بدون زحمة',
          'Single-icon size displaying your annual progress ring cleanly',
        ),
        icon: Icons.donut_large_rounded,
      ),
      (
        size: '2x1',
        title: tr('ويدجت مدمج (2×1)', 'Compact Widget (2×1)'),
        subtitle: tr(
          'الدائرة الملونة مع النسبة السنوية وعدد الأهداف المكتملة',
          'Colored progress ring with annual % and completed goals count',
        ),
        icon: Icons.crop_16_9_rounded,
      ),
      (
        size: '4x1',
        title: tr('شريط أفقي نحيف (4×1)', 'Slim Horizontal Strip (4×1)'),
        subtitle: tr(
          'شريط واحد بعرض الشاشة يعرض الدائرة وأقرب هدف للختم',
          'Full-width slim bar showing your progress ring and closest goal',
        ),
        icon: Icons.view_stream_rounded,
      ),
      (
        size: '4x2',
        title: tr('البطاقة الكاملة (4×2)', 'Full Dashboard Card (4×2)'),
        subtitle: tr(
          'الدائرة الكبيرة مع ملخص الأهداف وأقرب هدف للختم',
          'Large progress ring with goals summary and closest goal milestone',
        ),
        icon: Icons.dashboard_customize_rounded,
      ),
    ];

    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(
                    'اختر مقاس الويدجت للشاشة الرئيسية',
                    'Choose Home Screen Widget Size',
                  ),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'تقدر تضيف مقاس واحد أو أكثر على شاشة جوالك وكلهم يتحدثون تلقائياً:',
                    'Add one or more widgets to your home screen — all update automatically:',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                ...options.map(
                  (opt) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        Navigator.pop(sheetCtx);
                        await HomeWidgetService.updateWidget();
                        final pinned = await HomeWidgetService.requestPinWidget(
                          size: opt.size,
                        );
                        if (!parentContext.mounted) return;
                        if (!pinned) {
                          showDialog(
                            context: parentContext,
                            builder: (dCtx) => AlertDialog(
                              title: Text(
                                tr(
                                  'طريقة إضافة الويدجت للشاشة الرئيسية',
                                  'How to Add Home Screen Widget',
                                ),
                              ),
                              content: Text(
                                tr(
                                  '1. اضغط ضغطة مطولة على مساحة فارغة في شاشة جوالك الرئيسية.\n'
                                  '2. اختر (الأدوات / Widgets).\n'
                                  '3. ابحث عن تطبيق (أهدافي) وستجد المقاسات الأربعة (1×1، 2×1، 4×1، 4×2) — اسحب "${opt.title}" إلى شاشتك.',
                                  '1. Long-press an empty space on your phone home screen.\n'
                                  '2. Tap "Widgets".\n'
                                  '3. Find "Ahdafi / أهدافي" and drag "${opt.title}" onto your home screen.',
                                ),
                                style:
                                    const TextStyle(height: 1.6, fontSize: 13.5),
                              ),
                              actions: [
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx),
                                  child: Text(tr('تمام', 'Got It')),
                                ),
                              ],
                            ),
                          );
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color:
                                const Color(0xFF14B8A6).withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFF14B8A6)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                opt.icon,
                                color: const Color(0xFF14B8A6),
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.subtitle,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.add_circle_outline_rounded,
                              color: Color(0xFF14B8A6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showSmartWatchSyncSheet(BuildContext parentContext) async {
    final status = await HomeWidgetService.syncSmartWatch();
    if (!parentContext.mounted) return;

    showModalBottomSheet<void>(
      context: parentContext,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) {
        final palette = StitchPalette.of(sheetCtx);
        final connected = status.connectedCount > 0;
        final watchLabel = status.watchNames.trim().isNotEmpty
            ? status.watchNames
            : tr('ساعة Wear OS', 'Wear OS Watch');

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.watch_rounded,
                      color: Color(0xFF38BDF8),
                      size: 23,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          'أهدافي على الساعة الذكية (Wear OS)',
                          'Ahdafi on Smartwatch (Wear OS)',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: connected
                        ? const Color(0xFF10B981).withValues(alpha: 0.13)
                        : palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: connected
                          ? const Color(0xFF10B981).withValues(alpha: 0.45)
                          : palette.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        connected
                            ? Icons.bluetooth_connected_rounded
                            : Icons.bluetooth_searching_rounded,
                        color: connected
                            ? const Color(0xFF10B981)
                            : palette.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          connected
                              ? tr(
                                  'تم إرسال أهدافك الآن إلى: $watchLabel ✓',
                                  'Synced your goals now to: $watchLabel ✓',
                                )
                              : tr(
                                  'تم تجهيز بيانات المزامنة محلياً — ستصل للساعة تلقائياً فور اتصالها بالبلوتوث أو فتح تطبيق «أهدافي» على الساعة.',
                                  'Sync snapshot queued locally — it will sync automatically once your watch connects via Bluetooth.',
                                ),
                          style: TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    'كيف تضيف الويدجتات على ساعتك (Google Pixel Watch / Samsung Galaxy)؟',
                    'How to add widgets on your watch (Pixel Watch / Samsung Galaxy):',
                  ),
                  style: TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w900,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    '1️⃣ ويدجت السحب الجانبي (Tiles): اسحب يميناً أو يساراً من شاشة الساعة، اضغط مطولاً على الشاشة ثم (+) واختر «أهدافي • الدائرة السنوية» أو «أهدافي • أهم المجالات».\n'
                    '2️⃣ دائرة داخل عقارب الساعة (Complication): اضغط مطولاً على واجهة الساعة الرئيسية ⬅ تعديل (Customize) ⬅ اختر إحدى الدوائر الصغيرة وحدد «أهدافي 🎯».\n'
                    '3️⃣ التحديث من المعصم: افتح تطبيق «أهدافي» من الساعة واضغط (+1) أو (-0.1 كجم) ليتحدث رقمك في الموبايل تلقائياً.',
                    '1️⃣ Watch Tiles: Swipe left/right from your watch face, long-press, tap (+), and add "Ahdafi • Annual Ring" or "Ahdafi • Top Categories".\n'
                    '2️⃣ Watch Face Complication: Long-press your watch face ⬅ Customize ⬅ pick a complication slot and select "Ahdafi 🎯".\n'
                    '3️⃣ Wrist Updates: Open "Ahdafi" on your watch and tap (+1) or (-0.1 kg) to sync back to your phone automatically.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.55,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    await HomeWidgetService.syncSmartWatch();
                    if (sheetCtx.mounted) {
                      Navigator.pop(sheetCtx);
                    }
                    if (parentContext.mounted) {
                      showAppSnackBar(
                        parentContext,
                        message: tr(
                          'تم تحديث بيانات الساعة الذكية عبر البلوتوث ⌚✓',
                          'Smartwatch data synced over Bluetooth ⌚✓',
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: Text(
                    tr('إرسال مزامنة فورية الآن', 'Sync Now'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
