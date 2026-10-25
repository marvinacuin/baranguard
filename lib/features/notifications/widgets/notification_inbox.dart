import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:baranguard/core/theme/app_colors.dart';

typedef InboxEntry = ({String id, Map<String, dynamic> data});

String relativeNotificationTime(Object? value, DateTime now) {
  now = now.toLocal();
  final date =
      (value is Timestamp
              ? value.toDate()
              : value is DateTime
              ? value
              : null)
          ?.toLocal();
  if (date == null) return 'Time unavailable';
  final elapsed = now.toLocal().difference(date);
  if (elapsed.isNegative) {
    return elapsed.inMinutes > -1 ? 'Just now' : 'Time unavailable';
  }
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min ago';
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (!date.isBefore(yesterday) && date.isBefore(today)) return 'Yesterday';
  if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
  if (elapsed.inDays < 7) return '${elapsed.inDays}d ago';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

/// Presentation of the existing ordered stream; never deletes a document.
class NotificationInbox extends StatefulWidget {
  const NotificationInbox({
    required this.entries,
    required this.itemBuilder,
    required this.setHidden,
    super.key,
  });
  final List<InboxEntry> entries;
  final Widget Function(BuildContext, InboxEntry, String) itemBuilder;
  final Future<void> Function(String, bool) setHidden;

  @override
  State<NotificationInbox> createState() => _NotificationInboxState();
}

class _NotificationInboxState extends State<NotificationInbox> {
  bool _unreadOnly = false;
  String? _openId;
  final _busy = <String>{};
  final _hidden = <String, bool>{};
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant NotificationInbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final entry in widget.entries) {
      if (!_busy.contains(entry.id) &&
          _hidden[entry.id] == (entry.data['deletedByCitizen'] == true)) {
        _hidden.remove(entry.id);
      }
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _changeHidden(String id, bool hidden) async {
    if (_busy.contains(id)) return;
    setState(() {
      _busy.add(id);
      // Keep the prior visibility while Firestore emits a pending local write.
      _hidden[id] = !hidden;
    });
    try {
      await widget.setHidden(id, hidden);
      if (!mounted) return;
      setState(() {
        _rememberHidden(id, hidden);
        _openId = null;
      });
      if (hidden) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Notification deleted.'),
            action: SnackBarAction(
              label: 'UNDO',
              onPressed: () {
                if (mounted) _changeHidden(id, false);
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _rememberHidden(id, !hidden));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hidden
                ? 'Unable to delete notification. Please try again.'
                : 'Unable to restore notification. Please try again.',
          ),
          action: hidden
              ? null
              : SnackBarAction(
                  label: 'RETRY',
                  onPressed: () {
                    if (mounted) _changeHidden(id, false);
                  },
                ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  void _rememberHidden(String id, bool hidden) {
    final latest = widget.entries.where((entry) => entry.id == id);
    if (latest.isNotEmpty &&
        (latest.first.data['deletedByCitizen'] == true) == hidden) {
      _hidden.remove(id);
    } else {
      _hidden[id] = hidden;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.entries
        .where(
          (entry) =>
              !(_hidden[entry.id] ?? (entry.data['deletedByCitizen'] == true)),
        )
        .toList();
    final unread = visible.where((e) => e.data['isRead'] == false).length;
    final entries = _unreadOnly
        ? visible.where((e) => e.data['isRead'] == false).toList()
        : visible;
    final now = DateTime.now();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: !_unreadOnly,
                selectedColor: AppColors.primaryContainer,
                onSelected: (_) => setState(() {
                  _unreadOnly = false;
                  _openId = null;
                }),
              ),
              ChoiceChip(
                label: Text('Unread ($unread)'),
                selected: _unreadOnly,
                selectedColor: AppColors.primaryContainer,
                onSelected: (_) => setState(() {
                  _unreadOnly = true;
                  _openId = null;
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _unreadOnly
                          ? "You're all caught up!"
                          : 'No notifications yet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return _SwipeNotification(
                      key: ValueKey(entry.id),
                      open: _openId == entry.id,
                      busy: _busy.contains(entry.id),
                      onOpen: (open) =>
                          setState(() => _openId = open ? entry.id : null),
                      onDelete: () => _changeHidden(entry.id, true),
                      child: widget.itemBuilder(
                        context,
                        entry,
                        relativeNotificationTime(entry.data['createdAt'], now),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SwipeNotification extends StatefulWidget {
  const _SwipeNotification({
    required this.open,
    required this.busy,
    required this.onOpen,
    required this.onDelete,
    required this.child,
    super.key,
  });
  final bool open;
  final bool busy;
  final ValueChanged<bool> onOpen;
  final VoidCallback onDelete;
  final Widget child;
  @override
  State<_SwipeNotification> createState() => _SwipeNotificationState();
}

class _SwipeNotificationState extends State<_SwipeNotification> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    final width = (104 * MediaQuery.textScalerOf(context).scale(1)).clamp(
      104.0,
      152.0,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: width,
                  height: double.infinity,
                  child: ExcludeSemantics(
                    excluding: !widget.open,
                    child: IgnorePointer(
                      ignoring: !widget.open || widget.busy,
                      child: Material(
                        color: AppColors.error,
                        child: InkWell(
                          onTap: widget.onDelete,
                          child: Center(
                            child: widget.busy
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : const Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_outline,
                                        color: Colors.white,
                                      ),
                                      Text(
                                        'Delete',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              customSemanticsActions: {
                CustomSemanticsAction(
                  label: widget.open
                      ? 'Close delete action'
                      : 'Show delete action',
                ): () =>
                    widget.onOpen(!widget.open),
              },
              child: GestureDetector(
                onHorizontalDragStart: widget.busy
                    ? null
                    : (_) => _drag = widget.open ? -width : 0,
                onHorizontalDragUpdate: widget.busy
                    ? null
                    : (event) => setState(() {
                        _drag = ((_drag ?? 0) + event.delta.dx).clamp(
                          -width,
                          0,
                        );
                      }),
                onHorizontalDragEnd: widget.busy
                    ? null
                    : (event) {
                        final open =
                            event.primaryVelocity! < -300 ||
                            (event.primaryVelocity! <= 300 &&
                                (_drag ?? 0) < -width / 2);
                        setState(() => _drag = null);
                        widget.onOpen(open);
                      },
                onHorizontalDragCancel: () => setState(() => _drag = null),
                child: AnimatedContainer(
                  duration: _drag == null
                      ? const Duration(milliseconds: 160)
                      : Duration.zero,
                  transform: Matrix4.translationValues(
                    _drag ?? (widget.open ? -width : 0),
                    0,
                    0,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
