import 'package:flutter/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while it is in the tree. A sleeping phone would stop
/// the game it hosts, and on the table it would interrupt a hand.
class KeepAwake extends StatefulWidget {
  const KeepAwake({super.key, required this.child});
  final Widget child;

  @override
  State<KeepAwake> createState() => _KeepAwakeState();
}

class _KeepAwakeState extends State<KeepAwake> with WidgetsBindingObserver {
  /// The lobby and the table overlap for a moment during the transition.
  static int _holders = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _holders++;
    _apply();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Browsers drop the lock whenever the page is hidden.
    if (state == AppLifecycleState.resumed) _apply();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _holders--;
    _apply();
    super.dispose();
  }

  static Future<void> _apply() async {
    try {
      await WakelockPlus.toggle(enable: _holders > 0);
    } on Object catch (e) {
      // Not every browser allows it, and the game works without.
      debugPrint('Screen lock: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
