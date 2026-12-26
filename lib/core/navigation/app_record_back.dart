import 'package:flutter/material.dart';

import '../widgets/app_edge_back.dart';

/// The records open inside the shell's visible page, the latest last. They are
/// not routes, so the shell asks here before going back to another page.
class AppRecordBackController extends ChangeNotifier {
  final List<_AppRecordBackState> _openRecords = [];
  bool _notifyScheduled = false;
  bool _disposed = false;

  bool get hasOpenRecord => _openRecords.isNotEmpty;

  /// Closes the latest open record; false when there is none to close.
  bool closeLatest() {
    if (_openRecords.isEmpty) return false;
    _openRecords.last.widget.onBack();
    return true;
  }

  /// Adds or removes a record as it opens, closes or its page is hidden.
  void _setOpen(_AppRecordBackState record, bool open) {
    if (_openRecords.contains(record) == open) return;
    open ? _openRecords.add(record) : _openRecords.remove(record);
    _notifyAfterFrame();
  }

  /// Records change while the tree is building, when the shell cannot rebuild.
  void _notifyAfterFrame() {
    if (_notifyScheduled) return;
    _notifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  /// Stops a notification still waiting for the end of the frame.
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Gives the pages under the shell its [AppRecordBackController].
class AppRecordBackScope extends InheritedWidget {
  // Shares [controller] with every page in [child].
  const AppRecordBackScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final AppRecordBackController controller;

  /// Pages register again only when the controller itself is replaced.
  @override
  bool updateShouldNotify(AppRecordBackScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Closes a record opened inside a page with the phone's back button or the
/// edge swipe. No arrow is drawn on screen.
class AppRecordBack extends StatefulWidget {
  // Calls [onBack] to return from [child] to the page's own list.
  const AppRecordBack({super.key, required this.onBack, required this.child});

  final VoidCallback onBack;
  final Widget child;

  // Tracks whether the record is the one on screen.
  @override
  State<AppRecordBack> createState() => _AppRecordBackState();
}

class _AppRecordBackState extends State<AppRecordBack> {
  AppRecordBackController? _controller;

  /// Registers with the shell while visible. The shell keeps hidden pages
  /// alive with their tickers off, and a hidden record must not take the back.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context
        .dependOnInheritedWidgetOfExactType<AppRecordBackScope>()
        ?.controller;
    if (controller != _controller) _controller?._setOpen(this, false);
    _controller = controller;
    controller?._setOpen(this, TickerMode.valuesOf(context).enabled);
  }

  /// Hands the back button to the page once the record closes.
  @override
  void dispose() {
    _controller?._setOpen(this, false);
    super.dispose();
  }

  /// Outside the shell nothing else handles back, so the record does it.
  @override
  Widget build(BuildContext context) {
    if (_controller != null) return widget.child;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack();
      },
      child: AppEdgeBack(onBack: widget.onBack, child: widget.child),
    );
  }
}
