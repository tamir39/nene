import '../l10n/nene_language.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/branches_api.dart';
import '../data/branch_location.dart';
import '../data/user_profile.dart';
import '../session_controller.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart';

/// Where a status message belongs on screen, so it appears next to the
/// action that produced it.
enum _Topic { offices, location, route, link }

String _officeName(DemoBranch branch) => branch.name.replaceFirst(
  RegExp(r' (?:· )?demo$', caseSensitive: false),
  '',
);

CameraFit _officeFit(List<LatLng> points, {double maxZoom = 16}) =>
    CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.all(34),
      maxZoom: maxZoom,
    );

final _compact = TextButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 8),
);

class BranchMapScreen extends StatefulWidget {
  const BranchMapScreen({
    super.key,
    required this.session,
    required this.api,
    this.location,
    this.tileProvider,
  });
  final SessionController session;
  final BranchesApi api;
  final BranchLocation? location;
  // Allows offline widget verification without contacting the tile service.
  final TileProvider? tileProvider;
  @override
  State<BranchMapScreen> createState() => _BranchMapScreenState();
}

class _BranchMapScreenState extends State<BranchMapScreen> {
  final _map = MapController();
  BranchCatalog? _catalog;
  BranchRoute? _route;
  LatLng? _origin;
  bool _busy = false, _demo = false, _tileError = false;
  String? _message;
  _Topic _topic = _Topic.offices;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.session.authorized(
        widget.api.read,
        role: AppRole.customer,
      );
      if (mounted) setState(() => _catalog = result);
    } catch (_) {
      if (mounted) {
        setState(() {
          _topic = _Topic.offices;
          _message = context.tr('Couldn’t load the offices. Try again.');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fit() {
    final catalog = _catalog;
    if (catalog == null) return;
    final points =
        _route?.points ??
        [
          ?_origin,
          ...(_origin == null ? catalog.branches : catalog.nearby(_origin!))
              .map((b) => b.point),
        ];
    if (points.length > 1) {
      _map.fitCamera(_officeFit(points));
    } else if (points.isNotEmpty) {
      _map.move(points.first, 15);
    }
  }

  Future<void> _locate({required bool demo}) async {
    setState(() {
      _busy = true;
      _message = null;
      _route = null;
      _origin = null;
    });
    try {
      final point = demo
          ? _catalog!.demoOrigin
          : await (widget.location ?? DeviceBranchLocation()).current();
      if (!mounted) return;
      setState(() {
        _origin = point;
        _demo = demo;
      });
      _fit();
    } on BranchLocationException catch (e) {
      if (mounted) {
        setState(() {
          _topic = _Topic.location;
          _message = switch (e.message) {
            'Location services are off. Enable them, or use the demo starting point.' =>
              context.tr('Turn on location services, or start at TDTU.'),
            'Location permission is blocked. Allow it in browser or device settings, or use the demo starting point.' =>
              context.tr('Allow location in settings, or start at TDTU.'),
            'Could not get your location. On a phone, an HTTP LAN address may block location access. Use the demo starting point, or test location on localhost in Edge.' =>
              context.tr(
                'Can’t find your location. Try the TDTU starting point.',
              ),
            _ => e.message,
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _topic = _Topic.location;
          _message = context.tr(
            'Can’t find your location. Try the TDTU starting point.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _walk() async {
    final origin = _origin!;
    setState(() {
      _busy = true;
      _message = null;
      _route = null;
    });
    try {
      final route = await widget.session.authorized(
        (token) => widget.api.route(token, origin),
        role: AppRole.customer,
      );
      if (!mounted) return;
      if (route.branchId != _catalog!.nearby(origin).first.id) {
        throw FormatException(context.tr('Destination changed'));
      }
      setState(() => _route = route);
      _fit();
    } on BranchRouteException catch (e) {
      if (mounted) {
        setState(() {
          _topic = _Topic.route;
          _message =
              e.message == 'No demo office within 5 km of this starting point.'
              ? context.tr('No offices within 5 km of this starting point.')
              : e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _topic = _Topic.route;
          _message = context.tr(
            'Walking route unavailable. Check your connection and try again.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link(String url) async {
    try {
      if (await launchUrl(Uri.parse(url))) return;
    } catch (_) {
      /* Show failure without hiding attribution. */
    }
    if (mounted) {
      setState(() {
        _topic = _Topic.link;
        _message = context.tr('Could not open the map information link.');
      });
    }
  }

  /// The message for [topic], shown beside the action that produced it.
  Widget? _alert(_Topic topic, IconData icon) =>
      _message == null || _topic != topic ? null : _Alert(icon, _message!);

  Widget _marker(String label, {bool origin = false}) => Tooltip(
    message: label,
    child: Semantics(
      label: label,
      child: origin
          ? Center(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: NeneColors.brandTeal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: NeneColors.ink.withValues(alpha: .35),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            )
          : const Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 3)],
                ),
                child: SizedBox.square(
                  dimension: 34,
                  child: Icon(
                    Icons.location_on,
                    color: NeneColors.brandDeep,
                    size: 24,
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _officeMarkers(BuildContext mapContext, List<DemoBranch> offices) {
    final camera = MapCamera.of(mapContext);
    final groups = <({Offset anchor, List<DemoBranch> offices})>[];
    // Group pins that would overlap at this zoom. Each group is anchored to
    // an actual office and expands when the user zooms in.
    for (final office in offices) {
      final offset = camera.latLngToScreenOffset(office.point);
      final group = groups
          .where((group) => (group.anchor - offset).distanceSquared < 44 * 44)
          .firstOrNull;
      if (group == null) {
        groups.add((anchor: offset, offices: [office]));
      } else {
        group.offices.add(office);
      }
    }
    return MarkerLayer(
      markers: [
        for (final group in groups)
          Marker(
            point: group.offices.first.point,
            width: 44,
            height: 44,
            child: group.offices.length == 1
                ? _marker(_officeName(group.offices.first))
                : IconButton.filled(
                    tooltip: context.tr('{count} sample offices. Zoom in', {
                      'count': group.offices.length,
                    }),
                    onPressed: () => _map.fitCamera(
                      _officeFit(
                        group.offices.map((office) => office.point).toList(),
                        maxZoom: 18,
                      ),
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: NeneColors.brandDeep,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                    icon: FittedBox(
                      child: Text(
                        group.offices.length.toString(),
                        style: const TextStyle(
                          fontFeatures: neneTabularFigures,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
          ),
        if (_origin != null)
          Marker(
            point: _origin!,
            width: 44,
            height: 44,
            child: _marker(
              _demo
                  ? context.tr('TDTU starting point')
                  : context.tr('My location'),
              origin: true,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final nearby = catalog == null
        ? <DemoBranch>[]
        : _origin == null
        ? catalog.branches
        : catalog.nearby(_origin!);
    return WorkspaceContent(
      children: [
        NenePageIntro(
          title: context.tr('Find a Nene office'),
          description: context.tr(
            'Explore sample offices across Ho Chi Minh City. They offer no banking services.',
          ),
        ),
        if (catalog == null) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Pill(context.tr('Sample offices')),
          ),
          const SizedBox(height: 12),
          _busy
              ? _StateCard(
                  icon: Icons.map_outlined,
                  title: context.tr('Loading offices'),
                  child: LinearProgressIndicator(
                    semanticsLabel: context.tr('Loading map information'),
                  ),
                )
              : _StateCard(
                  icon: Icons.cloud_off_outlined,
                  title: context.tr('Offices unavailable'),
                  body: _message == null ? null : context.tr(_message!),
                  child: FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(context.tr('Retry offices')),
                  ),
                ),
        ],
        if (catalog != null) ...[
          _mapCard(catalog, nearby),
          if (_origin != null) ...[
            const SizedBox(height: 16),
            nearby.isEmpty
                ? _StateCard(
                    icon: Icons.wrong_location_outlined,
                    title: context.tr('No office nearby'),
                    body: context.tr(
                      'No offices within 5 km. Try the TDTU starting point.',
                    ),
                  )
                : _nearestCard(nearby.first),
          ],
          if (nearby.isNotEmpty) ...[
            const SizedBox(height: 24),
            SectionTitle(
              _origin == null
                  ? context.tr('All offices ({count})', {
                      'count': nearby.length,
                    })
                  : context.tr('Nearby offices ({count})', {
                      'count': nearby.length,
                    }),
            ),
          ],
          if (nearby.isNotEmpty)
            NeneSurface(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, branch) in nearby.indexed) ...[
                    if (index > 0) const Divider(indent: 72, endIndent: 16),
                    _OfficeTile(
                      branch,
                      meters: _origin == null
                          ? null
                          : branchDistance(_origin!, branch.point).round(),
                      nearest: _origin != null && index == 0,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _mapCard(BranchCatalog catalog, List<DemoBranch> nearby) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: NeneColors.line),
      boxShadow: const [
        BoxShadow(
          color: Color(0x12000000),
          blurRadius: 26,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Pill(context.tr('Sample offices')),
          ),
        ),
        SizedBox(
          height: 260,
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter:
                  catalog.branches.firstOrNull?.point ?? catalog.demoOrigin,
              initialZoom: 15,
              initialCameraFit: catalog.branches.length > 1
                  ? _officeFit([
                      for (final office in catalog.branches) office.point,
                    ])
                  : null,
              minZoom: 3,
              maxZoom: 18,
              interactionOptions: const InteractionOptions(
                flags:
                    InteractiveFlag.drag |
                    InteractiveFlag.pinchZoom |
                    InteractiveFlag.doubleTapZoom |
                    InteractiveFlag.scrollWheelZoom,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName:
                    'NeneCourseDemo (https://github.com/tamir39/nene)',
                tileProvider: widget.tileProvider,
                errorTileCallback: (_, _, _) {
                  if (mounted && !_tileError) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) setState(() => _tileError = true);
                    });
                  }
                },
              ),
              if (_route != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _route!.points,
                      color: NeneColors.brandDeep,
                      strokeWidth: 5,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
              Builder(
                builder: (mapContext) => _officeMarkers(mapContext, nearby),
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Material(
                    color: Colors.white.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(10),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: const TextStyle(
                          fontFamily: neneFontFamily,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () =>
                          _link('https://www.openstreetmap.org/copyright'),
                      child: const Text('© OpenStreetMap contributors'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_busy)
          LinearProgressIndicator(
            minHeight: 3,
            semanticsLabel: context.tr('Loading map information'),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.pinch_outlined, size: 18, color: NeneColors.muted),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      context.tr('Drag, pinch, or tap a group to zoom in'),
                      style: TextStyle(color: NeneColors.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () =>
                    _link('https://www.openstreetmap.org/fixthemap'),
                child: Text(context.tr('Fix the map')),
              ),
            ],
          ),
        ),
        if (_tileError)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: _Alert(
              Icons.cloud_off_outlined,
              context.tr(
                'Part of the map didn’t load. Use the list or reopen this screen.',
              ),
            ),
          ),
        if (_alert(_Topic.link, Icons.link_off_rounded) case final alert?)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: alert,
          ),
        const Divider(),
        _startCard(),
      ],
    ),
  );

  Widget _startCard() {
    final chosen = _origin != null;
    final alert = _alert(_Topic.location, Icons.location_off_outlined);
    return ColoredBox(
      color: NeneColors.surfaceSubtle,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _IconTile(
                  chosen
                      ? (_demo ? Icons.school_outlined : Icons.my_location)
                      : Icons.near_me_outlined,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Starting point'),
                        style: TextStyle(color: NeneColors.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        !chosen
                            ? context.tr('Choose where to start')
                            : _demo
                            ? context.tr('Starting at TDTU')
                            : context.tr('Starting from: your location'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (chosen) ...[
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Offices within 5 km, sorted by straight-line distance.',
                ),
                style: TextStyle(color: NeneColors.muted, fontSize: 13),
              ),
            ],
            if (alert != null) ...[const SizedBox(height: 14), alert],
            const SizedBox(height: 16),
            if (!chosen) ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _locate(demo: false),
                icon: const Icon(Icons.my_location),
                label: Text(context.tr('Use my location')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _locate(demo: true),
                icon: const Icon(Icons.school_outlined),
                label: Text(context.tr('Start at TDTU')),
              ),
            ] else
              // Changing the starting point is secondary once one is chosen.
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton.icon(
                    style: _compact,
                    onPressed: _busy ? null : () => _locate(demo: false),
                    icon: const Icon(Icons.my_location, size: 18),
                    label: Text(context.tr('Use my location')),
                  ),
                  TextButton.icon(
                    style: _compact,
                    onPressed: _busy ? null : () => _locate(demo: true),
                    icon: const Icon(Icons.school_outlined, size: 18),
                    label: Text(context.tr('Start at TDTU')),
                  ),
                ],
              ),
            const Divider(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: NeneColors.muted,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr(
                      'Nene uses your location once and doesn’t save it. The map provider sees the area you view. Asking for directions shares your starting point with the route provider.',
                    ),
                    style: TextStyle(color: NeneColors.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _nearestCard(DemoBranch branch) {
    final route = _route;
    final alert = _alert(_Topic.route, Icons.directions_off_outlined);
    return NeneSurface(
      tone: NeneSurfaceTone.subtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _IconTile(Icons.storefront_outlined, filled: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Pill(context.tr('Nearest office')),
                    const SizedBox(height: 6),
                    Text(
                      _officeName(branch),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      branch.area,
                      style: const TextStyle(
                        color: NeneColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (route != null) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Walking to {office}', {
                        'office': _officeName(branch),
                      }),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 20,
                      runSpacing: 8,
                      children: [
                        _RouteStat(
                          icon: Icons.directions_walk_rounded,
                          value: '${route.distanceMeters} m',
                        ),
                        _RouteStat(
                          icon: Icons.schedule_rounded,
                          value: context.tr('about {minutes} min', {
                            'minutes': (route.durationSeconds / 60).ceil(),
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('Shortest available walk to this sample office.'),
              style: TextStyle(color: NeneColors.muted, fontSize: 12.5),
            ),
          ],
          if (alert != null) ...[const SizedBox(height: 14), alert],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _walk,
            icon: const Icon(Icons.directions_walk),
            label: Text(context.tr('Walking route to nearest')),
          ),
          if (route != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontFamily: neneFontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () => _link('https://valhalla.openstreetmap.de'),
                child: Text(context.tr('Routing: Valhalla / FOSSGIS')),
              ),
            ),
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon, {this.filled = false});
  final IconData icon;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: filled ? NeneColors.brandTint : NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: filled ? NeneColors.brandDeep : NeneColors.ink),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: NeneColors.ink,
      ),
    ),
  );
}

class _RouteStat extends StatelessWidget {
  const _RouteStat({required this.icon, required this.value});
  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20, color: NeneColors.ink),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          value,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFeatures: neneTabularFigures,
          ),
        ),
      ),
    ],
  );
}

/// Inline status message with an icon, announced to assistive technology.
class _Alert extends StatelessWidget {
  const _Alert(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: NeneColors.warningSurface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: NeneColors.warning),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(text, style: const TextStyle(fontSize: 13.5)),
          ),
        ),
      ],
    ),
  );
}

/// Whole-section state (loading, unavailable, nothing nearby).
class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.title,
    this.body,
    this.child,
  });
  final IconData icon;
  final String title;
  final String? body;
  final Widget? child;

  @override
  Widget build(BuildContext context) => NeneSurface(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: NeneColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 28, color: NeneColors.ink),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (body != null) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              body!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: NeneColors.muted),
            ),
          ),
        ],
        if (child != null) ...[const SizedBox(height: 18), child!],
      ],
    ),
  );
}

class _OfficeTile extends StatelessWidget {
  const _OfficeTile(this.branch, {this.meters, this.nearest = false});
  final DemoBranch branch;
  final int? meters;
  final bool nearest;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _IconTile(Icons.storefront_outlined),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _officeName(branch),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                branch.area,
                style: const TextStyle(color: NeneColors.muted, fontSize: 13),
              ),
              if (meters != null) ...[
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    nearest
                        ? '{distance} m in a straight line · nearest'
                        : '{distance} m in a straight line',
                    {'distance': meters!},
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: NeneColors.ink,
                    fontFeatures: neneTabularFigures,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                context.tr('Sample office · No banking services'),
                style: TextStyle(color: NeneColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
