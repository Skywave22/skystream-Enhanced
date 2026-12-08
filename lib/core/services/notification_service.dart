import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands out the app's toast/snackbar service. Widgets listen to it directly
/// (the ListenableBuilder in m3_toast_overlay.dart); the provider only hands
/// it out. A manual [Provider], not `@riverpod`: riverpod_lint's
/// `unsupported_provider_value` rule passes an argument to a message that
/// takes none, which crashes the analysis server as soon as the rule fires on
/// a ChangeNotifier-valued functional provider - site ignores cannot filter a
/// diagnostic that never gets created.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

enum ToastType { info, success, error, extension }

class ToastItem {
  final String id;
  final String? title;
  final String message;
  final ToastType type;
  final IconData? icon;
  final Widget? leading;
  final Duration duration;
  final VoidCallback? onAction;
  final String? actionLabel;
  final DateTime createdAt;

  ToastItem({
    required this.id,
    this.title,
    required this.message,
    this.type = ToastType.info,
    this.icon,
    this.leading,
    this.duration = const Duration(milliseconds: 3000),
    this.onAction,
    this.actionLabel,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}

/// A global service to manage UI notifications (Material 3 Expressive Toasts & SnackBars)
/// without needing a [BuildContext].
class NotificationService extends ChangeNotifier {
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  final List<ToastItem> _toasts = [];
  List<ToastItem> get toasts => List.unmodifiable(_toasts);

  static const int maxToasts = 4;
  final Map<String, Timer> _dismissTimers = {};

  void showToast({
    String? title,
    required String message,
    ToastType type = ToastType.info,
    IconData? icon,
    Widget? leading,
    Duration duration = const Duration(milliseconds: 3000),
    VoidCallback? onAction,
    String? actionLabel,
  }) {
    final id = UniqueKey().toString();
    final item = ToastItem(
      id: id,
      title: title,
      message: message,
      type: type,
      icon: icon,
      leading: leading,
      duration: duration,
      onAction: onAction,
      actionLabel: actionLabel,
    );

    if (_toasts.length >= maxToasts) {
      final oldest = _toasts.first;
      dismissToast(oldest.id);
    }

    _toasts.add(item);
    notifyListeners();

    _dismissTimers[id] = Timer(duration, () {
      dismissToast(id);
    });
  }

  void dismissToast(String id) {
    _dismissTimers[id]?.cancel();
    _dismissTimers.remove(id);
    final index = _toasts.indexWhere((t) => t.id == id);
    if (index != -1) {
      _toasts.removeAt(index);
      notifyListeners();
    }
  }

  void pauseTimer(String id) {
    _dismissTimers[id]?.cancel();
  }

  void resumeTimer(
    String id, {
    Duration remaining = const Duration(milliseconds: 1500),
  }) {
    // A hover can end because the card was disposed rather than because the
    // pointer left - the layer stands down whole when the player opens - and
    // by then the toast may already be gone. Re-arming for an id that is no
    // longer in the queue strands a timer in the map that nothing will ever
    // cancel.
    if (!_toasts.any((t) => t.id == id)) return;
    _dismissTimers[id]?.cancel();
    _dismissTimers[id] = Timer(remaining, () {
      dismissToast(id);
    });
  }

  void showSuccess(
    String message, {
    String? title,
    IconData? icon,
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    showToast(
      title: title,
      message: message,
      type: ToastType.success,
      icon: icon ?? Icons.check_circle_rounded,
      duration: duration,
    );
  }

  void showError(
    String message, {
    String? title,
    IconData? icon,
    Duration duration = const Duration(milliseconds: 4000),
  }) {
    showToast(
      title: title,
      message: message,
      type: ToastType.error,
      icon: icon ?? Icons.error_outline_rounded,
      duration: duration,
    );
  }

  void showInfo(
    String message, {
    String? title,
    IconData? icon,
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    showToast(
      title: title,
      message: message,
      type: ToastType.info,
      icon: icon ?? Icons.info_outline_rounded,
      duration: duration,
    );
  }

  void showExtension(
    String message, {
    String? title,
    IconData? icon,
    Widget? leading,
    Duration duration = const Duration(milliseconds: 3200),
  }) {
    showToast(
      title: title,
      message: message,
      type: ToastType.extension,
      icon: icon ?? Icons.extension_rounded,
      leading: leading,
      duration: duration,
    );
  }

  void showSnackBar(
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
  }) {
    showToast(
      message: message,
      type: ToastType.info,
      duration: duration,
      onAction: action?.onPressed,
      actionLabel: action?.label,
    );
  }

  void clearSnackBars() {
    for (final timer in _dismissTimers.values) {
      timer.cancel();
    }
    _dismissTimers.clear();
    _toasts.clear();
    notifyListeners();
    messengerKey.currentState?.clearSnackBars();
  }
}
