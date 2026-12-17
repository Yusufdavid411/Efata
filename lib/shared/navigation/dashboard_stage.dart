import '../widgets/map_overlay_hit_gate.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/controllers/app_settings_controller.dart';
import '../../core/services/location_service.dart';
import '../widgets/app_bottom_navigation.dart';
import 'efata_motion_route.dart';

/// Owns the native map for the entire signed-in dashboard. Only the controls
/// and map configuration change when entering a task or opening an order.
class DashboardStage extends StatefulWidget {
  const DashboardStage({
    super.key,
    required this.driver,
    required this.index,
    required this.onTab,
    required this.home,
    required this.history,
    required this.profile,
    this.point,
    this.locationGranted = false,
  });

  final bool driver, locationGranted;
  final int index;
  final ValueChanged<int> onTab;
  final Widget Function(bool mapMode, VoidCallback toggle) home;
  final Widget history, profile;
  final LatLng? point;

  static DashboardStageState? of(BuildContext context) =>
      context.findAncestorStateOfType<DashboardStageState>();

  static Future<void> show(
    BuildContext context,
    Widget child, {
    bool replace = false,
  }) async {
    final stage = of(context);
    if (stage != null) {
      await stage.open(child);
    } else {
      final route = EfataMotionRoute<void>(builder: (_) => child);
      if (replace) {
        await Navigator.of(context).pushReplacement(route);
      } else {
        await Navigator.of(context).push(route);
      }
    }
  }

  static void dismiss(BuildContext context) {
    final stage = of(context);
    if (stage == null) {
      Navigator.maybePop(context);
    } else {
      stage.close();
    }
  }

  @override
  State<DashboardStage> createState() => DashboardStageState();
}

class DashboardStageState extends State<DashboardStage>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 570),
  );
  final _layer = ValueNotifier<GoogleMap?>(null);
  Object? _owner;
  GoogleMapController? _controller;
  LatLng? _passengerPoint;
  bool _mapMode = false, _closing = false, _changing = false;
  int _historyVersion = 0;
  bool get showingMap => _mapMode;

  @override
  void didUpdateWidget(covariant DashboardStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.point != oldWidget.point && oldWidget.point == null) center();
    if (widget.index == 1 && oldWidget.index != 1) _historyVersion++;
  }

  Widget? _detail;
  Completer<void>? _done;

  void _attach(Object owner, GoogleMap map) {
    if (!mounted || _detail == null) return;
    final changed = _owner != owner;
    _owner = owner;
    _layer.value = map;
    final controller = _controller;
    if (changed && controller != null) map.onMapCreated?.call(controller);
  }

  void _detach(Object owner) {
    if (mounted && owner == _owner) {
      _owner = null;
      _layer.value = null;
    }
  }

  Future<void> open(Widget next) async {
    if (_closing ||
        _changing ||
        !mounted ||
        (_detail != null && _motion.isAnimating))
      return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_detail != null) {
      setState(() => _changing = true);
      await _motion.animateBack(.5);
      if (!mounted) return;
      _changing = false;
    }
    final done = _done ??= Completer<void>();
    setState(() => _detail = KeyedSubtree(key: UniqueKey(), child: next));
    _motion.forward();
    return done.future;
  }

  Future<void> close() async {
    if (_detail == null || _closing || _changing) return;
    setState(() => _closing = true);
    FocusManager.instance.primaryFocus?.unfocus();
    await _motion.reverse();
    if (!mounted) return;
    setState(() {
      _closing = false;
      _detail = null;
      if (widget.index == 1) _historyVersion++;
      _owner = null;
      _layer.value = null;
    });
    _done?.complete();
    _done = null;
    center();
  }

  void center() {
    final point = widget.point ?? _passengerPoint;
    if (_detail == null && _mapMode && point != null) {
      _controller?.animateCamera(CameraUpdate.newLatLngZoom(point, 15));
    }
  }

  @override
  void initState() {
    super.initState();
    _mapMode = appSettingsController.mapBackground;
    appSettingsController.addListener(_syncBackground);
    if (_mapMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_centerBackground());
      });
    }
  }

  void _toggle() {
    unawaited(appSettingsController.updateMapBackground(!_mapMode));
  }

  void _syncBackground() {
    if (_mapMode == appSettingsController.mapBackground) return;
    setState(() => _mapMode = appSettingsController.mapBackground);
    unawaited(_centerBackground());
  }

  Future<void> _centerBackground() async {
    if (!_mapMode) return;
    if (!widget.driver) {
      final access = await LocationService.requestLocationAccess(
        automatic: true,
      ).catchError((_) => LocationAccessStatus.unavailable);
      if (!mounted || access != LocationAccessStatus.granted) return;
      final position = await LocationService.getCurrentPosition().catchError(
        (_) => null,
      );
      if (!mounted || position == null) return;
      setState(
        () => _passengerPoint = LatLng(position.latitude, position.longitude),
      );
    }
    center();
  }

  @override
  void dispose() {
    appSettingsController.removeListener(_syncBackground);
    _motion.dispose();
    _layer.dispose();
    _done?.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.index == 0;
    final detail = _detail;
    final showMap = home && _mapMode;
    final shade = home ? Colors.white : Theme.of(context).colorScheme.surface;
    return PopScope(
      canPop: detail == null,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) close();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: (detail == null && !showMap) || _closing || _changing,
              child: ValueListenableBuilder<GoogleMap?>(
                valueListenable: _layer,
                builder: (context, map, _) => GoogleMap(
                  key: const ValueKey('efata-dashboard-map'),
                  initialCameraPosition: const CameraPosition(
                    target: LatLng(9.0765, 7.3986),
                    zoom: 5.5,
                  ),
                  onMapCreated: (controller) {
                    _controller = controller;
                    final config = _layer.value;
                    if (config != null) {
                      config.onMapCreated?.call(controller);
                    } else {
                      center();
                    }
                  },
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  myLocationEnabled:
                      map?.myLocationEnabled ??
                      (showMap &&
                          (widget.locationGranted || _passengerPoint != null)),
                  onTap: map?.onTap,
                  style: map?.style,
                  mapType: map?.mapType ?? MapType.normal,
                  padding: map?.padding ?? EdgeInsets.zero,
                  polygons: map?.polygons ?? const {},
                  markers: map?.markers ?? const {},
                  polylines: map?.polylines ?? const {},
                  gestureRecognizers: map?.gestureRecognizers ?? const {},
                ),
              ),
            ),
            IgnorePointer(
              child: FadeTransition(
                opacity: _motion
                    .drive(CurveTween(curve: const Interval(0, .55)))
                    .drive(Tween(begin: 1.0, end: 0.0)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  color: showMap ? const Color(0xA60A202A) : shade,
                ),
              ),
            ),
            IgnorePointer(
              ignoring: detail != null,
              child: ExcludeSemantics(
                excluding: detail != null,
                child: Column(
                  children: [
                    if (widget.index == 1)
                      DashboardMotion(
                        edge: AxisDirection.up,
                        child: SafeArea(
                          bottom: false,
                          child: SizedBox(
                            height: kToolbarHeight,
                            child: AppBar(
                              primary: false,
                              title: Text(widget.driver ? 'Jobs' : 'Orders'),
                              automaticallyImplyLeading: false,
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: widget.index,
                        children: [
                          MapOverlayHitGate(
                            enabled: showMap,
                            child: widget.home(_mapMode, _toggle),
                          ),
                          DashboardMotion(
                            child: KeyedSubtree(
                              key: ValueKey(_historyVersion),
                              child: widget.history,
                            ),
                          ),
                          DashboardMotion(
                            child: SafeArea(
                              bottom: false,
                              child: widget.profile,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DashboardMotion(
                      edge: AxisDirection.down,
                      // The bar lives in the body, so exclude the status bar inset.
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: AppBottomNavigation(
                          isDriver: widget.driver,
                          currentIndex: widget.index,
                          onDestinationSelected: widget.onTab,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (detail != null)
              _TaskLayer(
                child: IgnorePointer(
                  ignoring: _closing || _changing,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: detail,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskLayer extends InheritedWidget {
  const _TaskLayer({required super.child});
  @override
  bool updateShouldNotify(_TaskLayer oldWidget) => false;
}

/// Outbound elements clear their edges before inbound elements enter.
/// Reversing the same timeline restores the dashboard and scroll positions.
class DashboardMotion extends StatelessWidget {
  const DashboardMotion({
    super.key,
    required this.child,
    this.edge = AxisDirection.left,
  });
  final Widget child;
  final AxisDirection edge;

  @override
  Widget build(BuildContext context) {
    final stage = DashboardStage.of(context);
    if (stage == null) return child;
    final incoming =
        context.dependOnInheritedWidgetOfExactType<_TaskLayer>() != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final progress = stage._motion.drive(
      CurveTween(
        curve: incoming
            ? const Interval(.5, 1, curve: Curves.easeOutCubic)
            : const Interval(0, .5, curve: Curves.easeInCubic),
      ),
    );
    final visible = incoming ? progress : ReverseAnimation(progress);
    final size = MediaQuery.sizeOf(context);
    final offset = switch (edge) {
      AxisDirection.left => Offset(-size.width, 0),
      AxisDirection.right => Offset(size.width, 0),
      AxisDirection.up => Offset(0, -size.height * .48),
      AxisDirection.down => Offset(0, size.height * .75),
    };
    // API-backed sheets may first mount after the main transition finishes.
    // Give these late controls their own entrance while keeping Back in sync.
    return TweenAnimationBuilder<double>(
      tween: Tween(
        begin: incoming && stage._motion.isCompleted && !reduced ? 0.0 : 1.0,
        end: 1.0,
      ),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, entry, child) => AnimatedBuilder(
        animation: visible,
        child: child,
        builder: (context, child) {
          final t = visible.value * entry;
          return IgnorePointer(
            ignoring: t < 1,
            child: Opacity(
              opacity: t,
              child: Transform.translate(
                offset: reduced ? Offset.zero : offset * (1 - t),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Unmounted GoogleMap configuration for a task. Standalone deep links can
/// mount it directly. Only the stage owns the controller on a dashboard.
class DashboardMapLayer extends StatefulWidget {
  const DashboardMapLayer({super.key, required this.map});
  final GoogleMap map;
  @override
  State<DashboardMapLayer> createState() => _DashboardMapLayerState();
}

class _DashboardMapLayerState extends State<DashboardMapLayer> {
  DashboardStageState? _stage;
  bool _queued = false;
  @override
  Widget build(BuildContext context) {
    final stage = _stage = DashboardStage.of(context);
    if (stage == null) return widget.map;
    if (!_queued) {
      _queued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _queued = false;
        if (mounted) stage._attach(this, widget.map);
      });
    }
    return const SizedBox.shrink();
  }

  @override
  void dispose() {
    final stage = _stage;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      stage?._detach(this);
    });
    super.dispose();
  }
}

class MapWorkspace extends StatelessWidget {
  const MapWorkspace({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.footer,
  });
  final Widget title, body;
  final List<Widget>? actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final stage = DashboardStage.of(context);
    if (stage == null)
      return Scaffold(
        appBar: AppBar(title: title, actions: actions),
        body: body,
        bottomNavigationBar: footer,
      );
    // Fill the gesture inset with the same surface as the booking sheet.
    // Keep all interactive controls above the system gesture area.
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: MediaQuery.paddingOf(context).bottom,
          child: ColoredBox(
            key: const ValueKey('map-bottom-inset'),
            color: Theme.of(context).colorScheme.surface,
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              DashboardMotion(
                edge: AxisDirection.up,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(22),
                    color: Theme.of(context).colorScheme.surface,
                    child: Row(
                      children: [
                        BackButton(onPressed: stage.close),
                        Expanded(
                          child: DefaultTextStyle(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium!
                                .copyWith(fontWeight: FontWeight.w800),
                            child: title,
                          ),
                        ),
                        ...?actions,
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: body),
              if (footer != null)
                DashboardMotion(edge: AxisDirection.down, child: footer!),
            ],
          ),
        ),
      ],
    );
  }
}

class DashboardBackgroundButton extends StatelessWidget {
  const DashboardBackgroundButton({
    super.key,
    required this.mapMode,
    required this.onTap,
  });
  final bool mapMode;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: mapMode ? 'Use white background' : 'Show map background',
    isSelected: mapMode,
    onPressed: onTap,
    icon: Icon(mapMode ? Icons.layers_clear_outlined : Icons.map_outlined),
  );
}
