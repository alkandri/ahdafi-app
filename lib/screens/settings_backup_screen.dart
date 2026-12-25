import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/goal_models.dart';
import '../services/home_widget_service.dart';
import '../services/pdf_report_service.dart';
import '../services/storage_backup_service.dart';
import '../utils/app_snackbar.dart';
import '../utils/pin_security.dart';
import '../utils/stitch_theme.dart';
import '../widgets/pie_chart_widget.dart';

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
  });

  @override
  State<SettingsBackupScreen> createState() => _SettingsBackupScreenState();
}

class _SettingsBackupScreenState extends State<SettingsBackupScreen> {
  String _formatBackupDate(String? iso) {
    if (iso == null || iso.isEmpty) return 'لم يتم حفظ نسخة خارجية بعد';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return 'محفوظة';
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
          title: const Text('رمز PIN الاحتياطي (4 إلى 6 أرقام)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'يُحفظ الرمز مشفراً باتجاه واحد (PBKDF2-SHA256) على جهازك فقط لفتح التطبيق مع البصمة:',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                maxLength: 6,
                keyboardType: TextInputType.number,
                obscureText: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'أدخل 4 إلى 6 أرقام',
                  errorText: pinError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final pin = pinCtrl.text.trim();
                if (!PinSecurityHelper.isValidPinFormat(pin)) {
                  setDialogState(() {
                    pinError = 'يجب إدخال رمز مكوّن من 4 إلى 6 أرقام';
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
              child: const Text('تفعيل القفل'),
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
              const Text(
                'النسخ والاستعادة السريعة بالنص',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 6),
              const Text(
                'يمكنك نسخ كود أهدافك والاحتفاظ به في الملاحظات أو إرساله لنفسك بالواتساب، أو لصق كود سابق لاستعادته فوراً:',
                style: TextStyle(fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonStr));
                  widget.db.lastBackupAtIso = DateTime.now().toIso8601String();
                  widget.onSettingsChanged();
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                  if (mounted) {
                    showAppSnackBar(
                      context,
                      message:
                          'تم نسخ كود النسخة الاحتياطية للحافظة بنجاح 📋',
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('نسخ بياناتي الحالية للحافظة'),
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
                decoration: const InputDecoration(
                  labelText: 'استعادة من كود منسوخ',
                  hintText: 'الصق كود النسخة الاحتياطية هنا...',
                  border: OutlineInputBorder(),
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
                label: const Text('استعادة البيانات من الكود الملصوق'),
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
          title: const Text('بدء سنة جديدة 📅'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: yrCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'السنة الجديدة',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'نسخ مجالات وأهداف السنة الحالية مع تصفير الأرقام',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'تبقى سنتك القديمة محفوظة في الأرشيف للمقارنة',
                  style: TextStyle(fontSize: 11.5),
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
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final yr = yrCtrl.text.trim();
                if (yr.isEmpty) return;
                Navigator.pop(ctx);
                await widget.onCreateNewYear(yr, copyCategoriesAndGoals);
              },
              child: const Text('إنشاء السنة'),
            ),
          ],
        ),
      ),
    );
  }

  void _showYearWrappedCardDialog() {
    final boundaryKey = GlobalKey();
    bool hideGoalCounts = false;
    final plan = widget.db.currentYearPlan;
    final annual = plan.annualPercentage(capAt100: widget.db.capAt100);
    final sortedCats = [...plan.categories]..sort(
        (a, b) => b
            .categoryPercentage(capAt100: widget.db.capAt100)
            .compareTo(a.categoryPercentage(capAt100: widget.db.capAt100)),
      );
    final topCat = sortedCats.isNotEmpty ? sortedCats.first : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RepaintBoundary(
                    key: boundaryKey,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'حصاد أهدافي السنوية • ${plan.year}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Theme(
                            data: ThemeData.dark(),
                            child: InteractiveGoalsPieChart(
                              categories: plan.categories,
                              year: plan.year,
                              annualPercentage: annual,
                              capAt100: widget.db.capAt100,
                              size: 190,
                            ),
                          ),
                          if (!hideGoalCounts) ...[
                            const SizedBox(height: 10),
                            Text(
                              'الأهداف المكتملة: ${plan.completedGoalsCount} من ${plan.totalGoalsCount}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          if (topCat != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'أعلى مجال إنجازاً: ${topCat.name} (${topCat.categoryPercentage(capAt100: widget.db.capAt100).round()}%)',
                              style: const TextStyle(
                                color: Color(0xFF14B8A6),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    dense: true,
                    title: const Text(
                      'إخفاء عدد الأهداف وعرض النسب فقط',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: hideGoalCounts,
                    onChanged: (v) =>
                        setModalState(() => hideGoalCounts = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            try {
                              final boundary = boundaryKey.currentContext
                                      ?.findRenderObject()
                                  as RenderRepaintBoundary?;
                              if (boundary == null) return;
                              final img =
                                  await boundary.toImage(pixelRatio: 3.0);
                              final byteData = await img.toByteData(
                                  format: ui.ImageByteFormat.png);
                              if (byteData == null) return;
                              await widget.storageService.shareSummaryCardPng(
                                byteData.buffer.asUint8List(),
                                plan.year,
                              );
                            } catch (_) {}
                          },
                          icon: const Icon(Icons.share_rounded, size: 18),
                          label: const Text('حفظ / مشاركة كصورة'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warnBackup = _needsBackupReminder(widget.db.lastBackupAtIso);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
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
                  const Expanded(
                    child: Text(
                      'النسخ الاحتياطي والاستعادة (Backup)',
                      style:
                          TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'احفظ نسخة خارجية على (Google Drive أو iCloud أو الواتساب لنفسك) حتى لا تضيع أهدافك أبداً لو تعطل الجهاز:',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'آخر نسخة احتياطية: ${_formatBackupDate(widget.db.lastBackupAtIso)}',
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
                label: const Text('حفظ ومشاركة نسخة احتياطية (.json)'),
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
                label: const Text('استعادة أهدافي من ملف نسخة احتياطية'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              TextButton(
                onPressed: _showTextBackupDialog,
                child: const Text(
                  'نسخ أو لصق كود النسخة الاحتياطية كنص سريع',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 2. YEARS, EXCEL EXPORT & YEAR WRAPPED CARD
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              if (widget.onOpenQuickReview != null) ...[
                ListTile(
                  leading: const Icon(Icons.bolt_rounded,
                      color: Color(0xFFF97316)),
                  title: const Text(
                    'الجرد الشهري السريع للأهداف بدقيقة',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'مراجعة وتحديث جميع أهدافك ورا بعض بشاشة واحدة',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: widget.onOpenQuickReview,
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.calendar_month_rounded,
                    color: Color(0xFF38BDF8)),
                title: const Text(
                  'بدء سنة جديدة (نسخ الأهداف وتصفير الأرقام)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _showStartNewYearDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.table_chart_rounded,
                    color: Color(0xFF10B981)),
                title: Text(
                  'تصدير جدول سنة ${widget.db.activeYear} كملف Excel',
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
                  'تصدير التقرير السنوي لسنة ${widget.db.activeYear} كملف PDF',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'تقرير رسمي ملون يشمل الدائرة وترتيب المجالات وجدول الأهداف',
                  style: TextStyle(fontSize: 11.5),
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
                        message:
                            'تعذر تصدير ملف التقرير حالياً، يرجى المحاولة مرة أخرى',
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded,
                    color: Color(0xFFEAB308)),
                title: const Text(
                  'بطاقة "حصاد السنة" كصورة للذكرى',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _showYearWrappedCardDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.widgets_rounded,
                    color: Color(0xFF14B8A6)),
                title: const Text(
                  'إضافة ويدجت الدائرة للشاشة الرئيسية (4 مقاسات)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'اختر المقاس المناسب لشاشتك: 1×1، 2×1، 4×1، أو 4×2 الكامل',
                  style: TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.add_to_home_screen_rounded),
                onTap: () => _showWidgetSizePickerSheet(context),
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
                      Text(
                        'نمط التصميم والألوان (Stitch Themes)',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: palette.text,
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
            color: StitchPalette.of(context).surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: StitchPalette.of(context).border),
            boxShadow: StitchPalette.of(context).subtleShadow,
          ),
          child: Column(
            children: [
              SwitchListTile(
                title: const Text(
                  'قفل التطبيق بالبصمة / FaceID',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'حماية خصوصية أهدافك الشخصية والمالية',
                  style: TextStyle(fontSize: 12),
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
                title: const Text(
                  'منع تصوير الشاشة (حماية إضافية)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'مغلق افتراضياً لتتمكن من تصوير شاشتك ومشاركة إنجازك بحرية',
                  style: TextStyle(fontSize: 12),
                ),
                value: widget.db.preventScreenshots,
                onChanged: (val) {
                  setState(() => widget.db.preventScreenshots = val);
                  widget.onSettingsChanged();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text(
                  'وضع سقف 100% للهدف الواحد',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'حتى لا يغطي الفائض (+100%) في مجال على نقص مجال آخر',
                  style: TextStyle(fontSize: 12),
                ),
                value: widget.db.capAt100,
                onChanged: (val) {
                  setState(() => widget.db.capAt100 = val);
                  widget.onSettingsChanged();
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text(
                  'المظهر الداكن (Dark Mode)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                value: widget.db.darkMode,
                onChanged: (val) {
                  setState(() => widget.db.darkMode = val);
                  widget.onSettingsChanged();
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.help_outline_rounded),
                title: const Text(
                  'إعادة عرض معالج البداية (خطوة بخطوة)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                onTap: widget.onReopenOnboardingGuide,
              ),
            ],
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
                  const Text(
                    'تواصل مع المطور',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                  Text(
                    'الإصدار 1.6.1',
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
                        message:
                            'تم نسخ إيميل المطور: alkandri13@gmail.com 📧',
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
                      const Expanded(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            'alkandri13@gmail.com',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'نسخ الإيميل',
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: 'alkandri13@gmail.com'),
                          );
                          if (context.mounted) {
                            showAppSnackBar(
                              context,
                              message:
                                  'تم نسخ الإيميل: alkandri13@gmail.com 📋',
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
        title: 'دائرة مصغّرة (1×1)',
        subtitle: 'بحجم أيقونة واحدة — تعرض الدائرة ونسبتك السنوية فقط بدون زحمة',
        icon: Icons.donut_large_rounded,
      ),
      (
        size: '2x1',
        title: 'ويدجت مدمج (2×1)',
        subtitle: 'الدائرة الملونة مع النسبة السنوية وعدد الأهداف المكتملة',
        icon: Icons.crop_16_9_rounded,
      ),
      (
        size: '4x1',
        title: 'شريط أفقي نحيف (4×1)',
        subtitle: 'شريط واحد بعرض الشاشة يعرض الدائرة وأقرب هدف للختم',
        icon: Icons.view_stream_rounded,
      ),
      (
        size: '4x2',
        title: 'البطاقة الكاملة (4×2)',
        subtitle: 'الدائرة الكبيرة مع ملخص الأهداف وأقرب هدف للختم',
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
                const Text(
                  'اختر مقاس الويدجت للشاشة الرئيسية',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'تقدر تضيف مقاس واحد أو أكثر على شاشة جوالك وكلهم يتحدثون تلقائياً:',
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
                              title:
                                  const Text('طريقة إضافة الويدجت للشاشة الرئيسية'),
                              content: Text(
                                '1. اضغط ضغطة مطولة على مساحة فارغة في شاشة جوالك الرئيسية.\n'
                                '2. اختر (الأدوات / Widgets).\n'
                                '3. ابحث عن تطبيق (أهدافي) وستجد المقاسات الأربعة (1×1، 2×1، 4×1، 4×2) — اسحب "${opt.title}" إلى شاشتك.',
                                style:
                                    const TextStyle(height: 1.6, fontSize: 13.5),
                              ),
                              actions: [
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx),
                                  child: const Text('تمام'),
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
}
