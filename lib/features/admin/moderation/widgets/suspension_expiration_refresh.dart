import 'dart:async';

import 'package:flutter/material.dart';

import '../models/citizen_moderation_model.dart';

/// Rebuilds Admin presentation at expiration without fetching or writing data.
class SuspensionExpirationRefresh extends StatefulWidget {
  const SuspensionExpirationRefresh({
    required this.moderations,
    required this.builder,
    @visibleForTesting this.now = DateTime.now,
    super.key,
  });

  final Iterable<CitizenModerationModel> moderations;
  final WidgetBuilder builder;
  final DateTime Function() now;

  @override
  State<SuspensionExpirationRefresh> createState() =>
      _SuspensionExpirationRefreshState();
}

class _SuspensionExpirationRefreshState
    extends State<SuspensionExpirationRefresh>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didUpdateWidget(SuspensionExpirationRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final now = widget.now();
    DateTime? next;
    for (final moderation in widget.moderations) {
      if (moderation.isSuspendedAt(now) &&
          (next == null || moderation.naturalEnd.isBefore(next))) {
        next = moderation.naturalEnd;
      }
    }
    if (next == null) return;
    // Allow for Timer's millisecond precision at the expiration boundary.
    _timer = Timer(next.difference(now) + const Duration(milliseconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _schedule();
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
