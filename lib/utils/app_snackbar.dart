import 'dart:async';
import 'package:material_ui/material_ui.dart';

/// Shows a floating, auto-dismissing SnackBar that ALWAYS closes after [duration],
/// even on Android devices where `MediaQuery.accessibleNavigation` is true
/// (which otherwise causes Flutter to keep SnackBars with actions open forever).
void showAppSnackBar(
  BuildContext context, {
  required String message,
  SnackBarAction? action,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  showAppSnackBarWithMessenger(
    messenger,
    message: message,
    action: action,
    duration: duration,
  );
}

void showAppSnackBarWithMessenger(
  ScaffoldMessengerState? messenger, {
  required String message,
  SnackBarAction? action,
  Duration? duration,
}) {
  if (messenger == null) return;
  final effectiveDuration = duration ??
      (action != null
          ? const Duration(seconds: 4)
          : const Duration(milliseconds: 2800));

  messenger.clearSnackBars();

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? controller;
  controller = messenger.showSnackBar(
    SnackBar(
      duration: effectiveDuration,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      dismissDirection: DismissDirection.horizontal,
      showCloseIcon: true,
      content: _AutoDismissSnackBarContent(
        duration: effectiveDuration,
        onTimeout: () {
          try {
            controller?.close();
          } catch (_) {}
        },
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      action: action,
    ),
  );
}

class _AutoDismissSnackBarContent extends StatefulWidget {
  final Duration duration;
  final VoidCallback onTimeout;
  final Widget child;

  const _AutoDismissSnackBarContent({
    required this.duration,
    required this.onTimeout,
    required this.child,
  });

  @override
  State<_AutoDismissSnackBarContent> createState() =>
      _AutoDismissSnackBarContentState();
}

class _AutoDismissSnackBarContentState
    extends State<_AutoDismissSnackBarContent> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () {
      if (mounted) {
        widget.onTimeout();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
