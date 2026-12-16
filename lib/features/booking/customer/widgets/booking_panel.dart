import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

enum BookingPanelStop {
  compact,
  review,
  expanded;

  static const reviewSize = .46;
  static const handleHeight = 72.0;

  double fraction(double height) => switch (this) {
    compact => math.min(handleHeight / height, .40),
    review => reviewSize,
    expanded => 1.0,
  };

  // While the map is covered, keep it framed for the return to review.
  double mapInset(double height) =>
      math.min(fraction(height), reviewSize) * height;
}

/// One sheet for map bookings. The handle always controls the sheet, even
/// when the passenger has scrolled halfway through a long form.
class BookingPanel extends StatefulWidget {
  const BookingPanel({
    super.key,
    required this.stop,
    required this.onSettled,
    required this.title,
    required this.child,
    this.amount,
    this.action,
    this.editing = false,
  });

  final BookingPanelStop stop;
  final ValueChanged<BookingPanelStop> onSettled;
  final String title;
  final String? amount;
  final Widget child;
  final Widget? action;
  final bool editing;

  @override
  State<BookingPanel> createState() => _BookingPanelState();
}

class _BookingPanelState extends State<BookingPanel> {
  final _sheet = DraggableScrollableController();
  late final _initialStop = widget.stop;
  static const _duration = Duration(milliseconds: 240);
  double _height = 0;

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(BookingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stop != widget.stop || oldWidget.editing != widget.editing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.editing) {
          _move(widget.stop, immediate: oldWidget.editing);
        }
      });
    }
  }

  void _move(BookingPanelStop stop, {bool immediate = false}) {
    if (!_sheet.isAttached) return;
    final target = stop.fraction(_height);
    if (immediate || MediaQuery.disableAnimationsOf(context)) {
      _sheet.jumpTo(target);
    } else if ((_sheet.size - target).abs() > .00001) {
      unawaited(
        _sheet.animateTo(
          target,
          duration: _duration,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  bool _onExtent(DraggableScrollableNotification event) {
    if (event.depth != 0 || widget.editing) return false;
    // Change GoogleMap padding only at a stop, never on every drag frame.
    for (final stop in BookingPanelStop.values) {
      if ((event.extent - stop.fraction(_height)).abs() > .00001) continue;
      if (stop != widget.stop) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !widget.editing &&
              _sheet.isAttached &&
              stop != widget.stop &&
              (_sheet.size - stop.fraction(_height)).abs() < .00001) {
            widget.onSettled(stop);
          }
        });
      }
      break;
    }
    return false;
  }

  void _release(double velocity) {
    final projected = _sheet.size - velocity.clamp(-1800, 1800) * .14 / _height;
    double distance(BookingPanelStop s) =>
        (s.fraction(_height) - projected).abs();
    _move(
      BookingPanelStop.values.reduce(
        (a, b) => distance(a) < distance(b) ? a : b,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final height = bounds.maxHeight;
        if (height <= 0) return const SizedBox.shrink();
        if (_height != 0 &&
            _height != height &&
            widget.stop == BookingPanelStop.compact) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                !widget.editing &&
                widget.stop == BookingPanelStop.compact) {
              _move(widget.stop, immediate: true);
            }
          });
        }
        _height = height;
        final min = BookingPanelStop.compact.fraction(height);
        final fixedAction =
            widget.action != null &&
            height >= 480 &&
            MediaQuery.textScalerOf(context).scale(16) <= 22;
        return NotificationListener<DraggableScrollableNotification>(
          onNotification: _onExtent,
          child: DraggableScrollableSheet(
            controller: _sheet,
            minChildSize: widget.editing ? 1 : min,
            initialChildSize: widget.editing
                ? 1
                : _initialStop.fraction(height),
            maxChildSize: 1,
            snap: !widget.editing,
            snapSizes: widget.editing
                ? null
                : const [BookingPanelStop.reviewSize],
            snapAnimationDuration: MediaQuery.disableAnimationsOf(context)
                ? const Duration(milliseconds: 1)
                : _duration,
            shouldCloseOnMinExtent: false,
            builder: (context, scroll) => Material(
              elevation: 12,
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, panel) {
                  final available = panel.maxHeight;
                  final handle = math.min(
                    BookingPanelStop.handleHeight,
                    min * height,
                  );
                  final compact = available <= handle + 1;
                  final expanded = available >= height - 1;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: math.min(available, handle),
                        child: _header(context, compact, expanded),
                      ),
                      Expanded(
                        child: ExcludeFocus(
                          excluding: compact,
                          child: SingleChildScrollView(
                            controller: scroll,
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: ClampingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                widget.child,
                                if (!fixedAction && widget.action != null)
                                  widget.action!,
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (fixedAction)
                        ClipRect(
                          child: Align(
                            heightFactor: ((available - handle - 48) / 96)
                                .clamp(0, 1),
                            alignment: Alignment.topCenter,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                              child: SizedBox(
                                width: double.infinity,
                                child: widget.action,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, bool compact, bool expanded) {
    final theme = Theme.of(context);
    void toggle() {
      if (widget.editing) {
        FocusScope.of(context).unfocus();
      } else {
        _move(
          compact || expanded
              ? BookingPanelStop.review
              : BookingPanelStop.expanded,
        );
      }
    }

    return GestureDetector(
      key: const ValueKey('booking-panel-handle'),
      behavior: HitTestBehavior.opaque,
      onTap: toggle,
      onVerticalDragUpdate: widget.editing
          ? null
          : (details) {
              _sheet.jumpTo(
                (_sheet.size - details.delta.dy / _height).clamp(0.0, 1.0),
              );
            },
      onVerticalDragEnd: widget.editing
          ? null
          : (details) => _release(details.velocity.pixelsPerSecond.dy),
      onVerticalDragCancel: widget.editing ? null : () => _release(0),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 8,
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                color: theme.colorScheme.outlineVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.amount != null)
                  Flexible(
                    fit: FlexFit.loose,
                    child: Text(
                      widget.amount!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (widget.editing)
                  IconButton(
                    tooltip: 'Hide keyboard',
                    onPressed: toggle,
                    icon: const Icon(Icons.keyboard_hide_outlined),
                  )
                else ...[
                  if (!expanded)
                    IconButton(
                      tooltip: 'Expand booking panel',
                      onPressed: () => _move(BookingPanelStop.expanded),
                      icon: const Icon(Icons.keyboard_arrow_up_rounded),
                    ),
                  if (!compact)
                    IconButton(
                      tooltip: 'Minimise booking panel',
                      onPressed: () => _move(BookingPanelStop.compact),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
