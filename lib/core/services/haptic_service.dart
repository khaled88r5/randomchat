import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final hapticsEnabledProvider = StateProvider<bool>((ref) => true);

class HapticService {
  static void light(WidgetRef ref) {
    if (ref.read(hapticsEnabledProvider)) {
      HapticFeedback.lightImpact();
    }
  }

  static void medium(WidgetRef ref) {
    if (ref.read(hapticsEnabledProvider)) {
      HapticFeedback.mediumImpact();
    }
  }

  static void heavy(WidgetRef ref) {
    if (ref.read(hapticsEnabledProvider)) {
      HapticFeedback.heavyImpact();
    }
  }

  static void selection(WidgetRef ref) {
    if (ref.read(hapticsEnabledProvider)) {
      HapticFeedback.selectionClick();
    }
  }
}
