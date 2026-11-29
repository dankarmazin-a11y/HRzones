import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/app_theme.dart';
import '../../app_services.dart';
import '../../hr/hr_monitor.dart';
import '../../data/database.dart' show RunActivity;
import '../../run/gait.dart';
import '../../run/geo.dart';
import '../../run/location_source.dart';
import '../../run/route_zones.dart';
import '../../run/run_session.dart';
import '../../workout/stats.dart';
import '../timer_style.dart';
import '../number_input.dart';
import '../zone_colors.dart';
import 'run_map.dart';
import 'run_plans.dart';
import 'run_start.dart';
import 'run_records.dart' show formatThousands;
import 'run_summary_screen.dart';
import '../theme/emblems.dart';
import '../../units/units.dart';

/// The run being recorded: distance, time, pace, heart rate; pause / finish.
/// Bold white numbers on a dark background (readable while running).
class LiveRunScreen extends StatefulWidget {
  const LiveRunScreen({super.key});

  /// Numbers or map (kept while the app runs).
  static bool showMap = false;

  @override
  State<LiveRunScreen> createState() => _LiveRunScreenState();
}

class _LiveRunScreenState extends State<LiveRunScreen> {
  static const _bg = TimerStyle.neutralBackground;
  bool _screenHeld = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = Services.of(context);
      // handlebar mount: the screen stays on during a ride
      if (s.run.riding && !s.run.treadmill && s.rideScreenOn) {
        _screenHeld = true;
        keepScreenOn(true);
      }
    });
  }

  @override
  void dispose() {
    if (_screenHeld) keepScreenOn(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = Services.of(context).run;
    final map = LiveRunScreen.showMap && !run.treadmill;
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: run.paused ? TimerStyle.restBackground : _bg,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            leading: IconButton(
              key: const Key('minimizeRun'),
              tooltip: 'Back to the app',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              run.autoPaused
                  ? 'Auto-paused'
                  : run.paused
                  ? 'Paused'
                  : switch (run.chosen) {
                      RunActivity.walk => run.treadmill ? 'Treadmill walk' : 'Walk',
                      RunActivity.hike => 'Hike',
                      RunActivity.run => run.treadmill ? 'Treadmill run' : 'Run',
                      RunActivity.ride => run.treadmill ? 'Indoor ride' : 'Ride',
                    },
            ),
            actions: [
              if (!run.treadmill) _GpsChip(status: run.gps),
              if (!run.treadmill)
                IconButton(
                  key: const Key('toggleRunMap'),
                  tooltip: map ? 'Show numbers' : 'Show map',
                  icon: Icon(map ? Icons.speed : Icons.map_outlined),
                  onPressed: () => setState(() => LiveRunScreen.showMap = !map),
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            child: !run.active
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      if (run.plan != null)
                        ValueListenableBuilder<int>(
                          valueListenable: run.ticks,
                          builder: (context, _, _) => PlanBanner(
                            plan: run.plan!,
                            metres: run.distanceM,
                            seconds: run.moving.inMilliseconds / 1000,
                            onSkip: run.skipPlanStep,
                          ),
                        ),
                      ValueListenableBuilder<String?>(
                        valueListenable: run.liveProblem,
                        builder: (context, why, _) => why == null
                            ? const SizedBox.shrink()
                            : Container(
                                key: const Key('liveCardProblem'),
                                width: double.infinity,
                                margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'No lock-screen card: $why',
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                ),
                              ),
                      ),
                      if (run.autoPaused)
                        Container(
                          key: const Key('autoPausedBanner'),
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            'Stopped at ${formatKm(run.distanceM)} – carries on when you ride again',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (map) ...[
                        Expanded(child: _LiveMap(run: run)),
                        ValueListenableBuilder<int>(
                          valueListenable: run.ticks,
                          builder: (context, _, _) => _Strip(run: run),
                        ),
                      ] else
                        Expanded(
                          child: ValueListenableBuilder<int>(
                            valueListenable: run.ticks,
                            builder: (context, _, _) => _Numbers(run: run),
                          ),
                        ),
                      if (run.location.isSimulated && run.location is SimulatedLocationSource)
                        _SimulatedControls(source: run.location as SimulatedLocationSource),
                      _Controls(run: run),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// One number on the live screen (any of them can be the big one).
class _Stat {
  const _Stat(this.id, this.value, this.label, this.key);

  final String id;
  final String value;
  final String label;
  final Key key;
}

/// The numbers for this outing: the big one on top (tap a small one to swap –
/// the choice is remembered per activity), the rest underneath, then heart
/// rate and cadence.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.run});

  final RunSession run;

  /// Setting name for the big number: per activity, treadmill/indoor apart.
  static String bigKey(RunSession run) => '${run.chosen.name}${run.treadmill ? '.indoor' : ''}';

  List<_Stat> _stats() {
    final t = run.treadmill;
    final ride = run.riding;
    final distance = _Stat(
      'distance',
      formatKm(run.distanceM),
      Units.mi ? 'Miles' : 'Kilometres',
      const Key('runDistance'),
    );
    final time = _Stat('time', formatDuration(run.moving), ride ? 'Moving time' : 'Time', const Key('runTime'));
    final steps = run.steps == null
        ? null
        : _Stat('steps', formatThousands(run.steps!), 'Steps', const Key('walkSteps'));
    final climb = run.climbM == null
        ? null
        : _Stat('climb', '${run.climbM!.round()} m', 'Climbed', const Key('hikeClimb'));
    // Bluetooth bike sensors (rides): watts, W/kg, pedal turns per minute
    final b = ride ? run.bike : null;
    final power = b == null || !b.hasPower
        ? null
        : _Stat('power', run.powerW == null ? '–' : '${run.powerW}', 'Watts', const Key('ridePower'));
    final wkg = run.wattsPerKg == null
        ? null
        : _Stat('wkg', run.wattsPerKg!.toStringAsFixed(1), 'W/kg', const Key('rideWkg'));
    final rpm = b == null || !b.hasCadence
        ? null
        : _Stat(
            'cadence',
            run.bikeCadence == null ? '–' : '${run.bikeCadence!.round()}',
            'Cadence rpm',
            const Key('rideCadence'),
          );
    final wheel = t && b != null && b.hasSpeed;
    return switch (run.chosen) {
      RunActivity.ride when t => [
        if (wheel)
          _Stat('speed', formatSpeed(run.currentPace, unit: false), 'Speed ${Units.speed}', const Key('rideSpeed')),
        time,
        if (wheel) distance,
        ?power,
        ?rpm,
        ?wkg,
      ],
      _ when t => [time, ?steps],
      RunActivity.run => [
        distance,
        time,
        _Stat('pace', formatPace(run.currentPace), 'Pace ${Units.pace}', const Key('runPace')),
        _Stat('avgPace', formatPace(run.avgPace), 'Avg pace', const Key('runAvgPace')),
      ],
      RunActivity.walk => [
        ?steps,
        distance,
        time,
        _Stat('avgPace', formatPace(run.avgPace), 'Pace ${Units.pace}', const Key('runAvgPace')),
      ],
      RunActivity.hike => [?climb, distance, time, ?steps],
      RunActivity.ride => [
        _Stat('speed', formatSpeed(run.currentPace, unit: false), 'Speed ${Units.speed}', const Key('rideSpeed')),
        distance,
        time,
        _Stat('avgSpeed', formatSpeed(run.avgPace, unit: false), 'Avg ${Units.speed}', const Key('rideAvgSpeed')),
        _Stat(
          'topSpeed',
          run.maxSpeedMs == null ? '–' : Units.speedOut(run.maxSpeedMs!).toStringAsFixed(1),
          'Top ${Units.speed}',
          const Key('rideTopSpeed'),
        ),
        ?power,
        ?rpm,
        ?wkg,
        ?climb,
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    // rebuilds at once when another number is made big (not only on the next tick)
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: s.bigStats,
      builder: (context, chosen, _) => _build(context, s, chosen),
    );
  }

  Widget _build(BuildContext context, AppServices s, Map<String, String> chosen) {
    final bright = AppTheme.of(context).bright;
    const label = TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600);
    const small = TextStyle(
      color: Colors.white,
      fontSize: 34,
      fontWeight: FontWeight.w800,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final stats = _stats();
    final wanted = chosen[bigKey(run)];
    final big = stats.where((x) => x.id == wanted).firstOrNull ?? stats.first;
    final rest = [
      for (final x in stats)
        if (x != big) x,
    ];
    Widget smallStat(_Stat x) => Expanded(
      child: InkWell(
        key: Key('stat_${x.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => s.setBigStat(bigKey(run), x.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              FittedBox(
                child: Text(x.value, key: x.key, style: small),
              ),
              Text(x.label, style: label),
            ],
          ),
        ),
      ),
    );
    final rows = <Widget>[
      for (var i = 0; i < rest.length; i += 3)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [for (final x in rest.skip(i).take(3)) smallStat(x)]),
        ),
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // the big number: swaps smoothly when another one is tapped
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
          ),
          child: Column(
            key: ValueKey('big_${big.id}'),
            children: [
              FittedBox(
                child: Text(big.value, key: big.key, style: TimerStyle.digits.copyWith(fontSize: 120)),
              ),
              Text(
                big.label,
                key: const Key('bigStatLabel'),
                style: label.copyWith(color: bright, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        if (run.chosen == RunActivity.run) _WalkingPill(run: run),
        const SizedBox(height: 20),
        ...rows,
        _GhostChip(run: run),
        _ZoneGoalChip(run: run),
        const SizedBox(height: 24),
        const _HeartRate(),
        if (!run.riding) _Cadence(run: run),
      ],
    );
    // Small phones: everything shrinks to fit instead of overflowing.
    return LayoutBuilder(
      builder: (context, box) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: box.maxWidth,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: column),
          ),
        ),
      ),
    );
  }
}

class _HeartRate extends StatelessWidget {
  const _HeartRate();

  @override
  Widget build(BuildContext context) {
    final hr = HrScope.of(context);
    if (!hr.running) return const SizedBox.shrink();
    final bpm = hr.bpm;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.favorite, color: AppColors.heart, size: 32),
            const SizedBox(width: 8),
            Text(
              bpm == null ? '––' : '$bpm',
              key: const Key('runHr'),
              style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900),
            ),
            const SizedBox(width: 6),
            const Text('bpm', style: TextStyle(color: Colors.white70, fontSize: 16)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (hr.zone != null) ...[
              Container(
                key: const Key('runZone'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: zoneColor(hr.zone!.number), borderRadius: BorderRadius.circular(7)),
                child: Text(
                  'Zone ${hr.zone!.number}',
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text('Target ${hr.range}', style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ],
        ),
      ],
    );
  }
}

class _GpsChip extends StatelessWidget {
  const _GpsChip({required this.status});

  final GpsStatus status;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (status) {
      GpsStatus.off => ('GPS off', Colors.white54),
      GpsStatus.searching => ('Finding GPS…', TimerStyle.readyAccent),
      GpsStatus.good => ('GPS', TimerStyle.workAccent),
      GpsStatus.weak => ('Weak GPS', Colors.orangeAccent),
    };
    return Row(
      key: const Key('gpsStatus'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(status == GpsStatus.good ? Icons.gps_fixed : Icons.gps_not_fixed, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.run});

  final RunSession run;

  Future<void> _finish(BuildContext context) async {
    final nav = Navigator.of(context);
    final tooShort = !run.treadmill && run.distanceM < 50;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Finish run?', textAlign: TextAlign.center),
        content: Text(
          run.treadmill
              ? 'Treadmill run, ${formatDuration(run.moving)}. Next: the distance.'
              : tooShort
              ? 'This run is shorter than 50 m. Save it anyway?'
              : '${formatKm(run.distanceM)} ${Units.d} in ${formatDuration(run.moving)}',
        ),
        // One above the other, Save biggest and boldest.
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                key: const Key('saveRun'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(60),
                  textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 22, fontWeight: FontWeight.w800),
                ),
                onPressed: () => Navigator.pop(c, 'save'),
                child: const Text('Save'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(c),
                child: const Text('Keep going'),
              ),
              const SizedBox(height: 6),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () => Navigator.pop(c, 'discard'),
                child: const Text('Discard'),
              ),
            ],
          ),
        ],
      ),
    );
    if (choice == 'discard') {
      if (!context.mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Discard this run?'),
          content: const Text('The route and time will be deleted.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
          ],
        ),
      );
      if (sure != true) return;
      await run.discard();
      nav.pop();
    } else if (choice == 'save') {
      if (run.treadmill) {
        if (context.mounted) await _finishTreadmill(context);
        return;
      }
      final id = await run.finish();
      if (id != null) runVibration(times: 2);
      final note = run.takeLabelNote();
      if (id != null) {
        await nav.pushReplacement(
          MaterialPageRoute(
            builder: (_) => RunSummaryScreen(runId: id, note: note),
          ),
        );
      }
    }
  }

  /// Treadmill: the distance from the treadmill's display.
  Future<void> _finishTreadmill(BuildContext context) async {
    final nav = Navigator.of(context);
    // indoor ride with a speed sensor: its distance, ready to confirm
    final measured = run.riding && run.distanceM > 0 ? double.parse(Units.toD(run.distanceM).toStringAsFixed(2)) : null;
    final km = await promptNumber(
      context,
      title: run.riding
          ? 'Distance (${Units.d})${measured != null ? ' – from the speed sensor' : ' – from the trainer'}'
          : 'Distance (${Units.d}) – from the treadmill',
      initial: measured ?? (Units.mi ? 3 : 5),
      decimal: true,
      min: 0,
      max: 300,
      suffix: Units.d,
    );
    if (km == null) return;
    final id = await run.finish(distanceM: Units.fromD(km.toDouble()));
    if (id == null) return;
    runVibration(times: 2);
    final note = run.takeLabelNote();
    await nav.pushReplacement(
      MaterialPageRoute(
        builder: (_) => RunSummaryScreen(runId: id, note: note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const big = Size(96, 96);
    final t = AppTheme.of(context);
    Widget round({
      required Key key,
      required IconData icon,
      required String label,
      required Color color,
      required VoidCallback onTap,
    }) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.fromSize(
          size: big,
          child: FilledButton(
            key: key,
            style: FilledButton.styleFrom(
              shape: const CircleBorder(),
              backgroundColor: color,
              foregroundColor: onColor(color),
              padding: EdgeInsets.zero,
            ),
            onPressed: onTap,
            child: Icon(icon, size: 48),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: run.paused
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                round(
                  key: const Key('finishRun'),
                  icon: Icons.stop,
                  label: 'Finish',
                  color: Colors.white,
                  onTap: () => _finish(context),
                ),
                round(
                  key: const Key('resumeRun'),
                  icon: Icons.play_arrow,
                  label: 'Resume',
                  color: t.bright,
                  onTap: () {
                    runVibration();
                    run.resume();
                  },
                ),
              ],
            )
          : Center(
              child: round(
                key: const Key('pauseRun'),
                icon: Icons.pause,
                label: 'Pause',
                color: t.bright,
                onTap: () {
                  runVibration();
                  run.pause();
                },
              ),
            ),
    );
  }
}

/// Web preview / tests: change the pretend runner's pace.
class _SimulatedControls extends StatefulWidget {
  const _SimulatedControls({required this.source});

  final SimulatedLocationSource source;

  @override
  State<_SimulatedControls> createState() => _SimulatedControlsState();
}

class _SimulatedControlsState extends State<_SimulatedControls> {
  @override
  Widget build(BuildContext context) {
    final s = widget.source;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Text(
            'Simulated GPS (preview) · pace ${formatPace(s.paceSecPerKm)} ${Units.pace}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          Slider(
            min: 180,
            max: 600,
            value: s.paceSecPerKm.clamp(180, 600),
            onChanged: (v) => setState(() => s.paceSecPerKm = v),
          ),
        ],
      ),
    );
  }
}

/// Map view while running: follows you until you drag it; ◎ follows again.
class _LiveMap extends StatefulWidget {
  const _LiveMap({required this.run});

  final RunSession run;

  @override
  State<_LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<_LiveMap> {
  final _map = MapController();
  bool _follow = true;
  bool _ready = false;
  int _count = -1;
  RouteSegments _segments = const [];

  @override
  void initState() {
    super.initState();
    widget.run.ticks.addListener(_onTick);
  }

  @override
  void dispose() {
    widget.run.ticks.removeListener(_onTick);
    _map.dispose();
    super.dispose();
  }

  LatLng? get _here {
    final r = widget.run.route;
    return r.isEmpty ? null : LatLng(r.last.lat, r.last.lon);
  }

  void _onTick() {
    final route = widget.run.route;
    if (route.length == _count) return; // nothing new
    setState(() {
      _count = route.length;
      _segments = routeSegments(route.map((p) => (lat: p.lat, lon: p.lon, segment: p.segment)));
    });
    final here = _here;
    if (_follow && _ready && here != null) _map.move(here, _map.camera.zoom);
  }

  /// With heart rate: the line in zone colours (as on the summary).
  List<(List<LatLng>, Color)>? _zoneColored(BuildContext context) {
    final hr = HrScope.of(context);
    final route = widget.run.route;
    if (!hr.running || !route.any((p) => p.hr != null)) return null;
    return [
      for (final piece in zonePieces([
        for (final p in route) (time: p.time, lat: p.lat, lon: p.lon, segment: p.segment, hr: p.hr),
      ], hr.zones))
        ([for (final p in piece.points) LatLng(p.lat, p.lon)], zoneColor(piece.zone)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_count < 0) {
      _count = widget.run.route.length;
      _segments = routeSegments(widget.run.route.map((p) => (lat: p.lat, lon: p.lon, segment: p.segment)));
    }
    return Stack(
      children: [
        Positioned.fill(
          child: RunMap(
            key: const Key('liveMap'),
            segments: _segments,
            colored: _zoneColored(context),
            controller: _map,
            current: _here ?? RunMap.fallbackCenter,
            fitRoute: false,
            onUserMove: () => _follow ? setState(() => _follow = false) : null,
            onReady: () => _ready = true,
          ),
        ),
        if (!_follow)
          Positioned(
            right: 12,
            bottom: 24,
            child: FloatingActionButton.small(
              key: const Key('followMe'),
              tooltip: 'Follow me',
              onPressed: () {
                setState(() => _follow = true);
                final here = _here;
                if (here != null && _ready) _map.move(here, _map.camera.zoom);
              },
              child: const Icon(Icons.my_location),
            ),
          ),
      ],
    );
  }
}

/// Distance / time / pace under the live map.
class _Strip extends StatelessWidget {
  const _Strip({required this.run});

  final RunSession run;

  @override
  Widget build(BuildContext context) {
    Widget stat(String value, String label, Key key) => Expanded(
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              key: key,
              style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
            ),
          ),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
      child: Row(
        children: [
          stat(formatKm(run.distanceM), Units.d, const Key('runDistance')),
          stat(formatDuration(run.moving), 'Time', const Key('runTime')),
          stat(formatPace(run.currentPace), 'Pace ${Units.pace}', const Key('runPace')),
        ],
      ),
    );
  }
}

/// Steps per minute from the phone's motion chip (hidden when unknown).
class _Cadence extends StatelessWidget {
  const _Cadence({required this.run});

  final RunSession run;

  @override
  Widget build(BuildContext context) {
    final c = run.cadence;
    if (c == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'Cadence ${c.round()} spm',
        key: const Key('runCadence'),
        style: const TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Racing an earlier run: "Ahead 0:12" (green) / "Behind 0:08" (orange).
/// Time-in-zone goal (owner's idea 2): "In zone 12:40 / 20:00", full = ✓.
class _ZoneGoalChip extends StatelessWidget {
  const _ZoneGoalChip({required this.run});

  final RunSession run;

  @override
  Widget build(BuildContext context) {
    if (run.zoneGoalMin <= 0) return const SizedBox.shrink();
    final goal = run.zoneGoalMin * 60;
    final done = run.zoneGoalDone;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        key: const Key('zoneGoalChip'),
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              done
                  ? '✓ ${run.zoneGoalMin} min in zone'
                  : 'In zone ${formatDuration(Duration(seconds: run.zoneSecs))} / ${formatDuration(Duration(seconds: goal))}',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 180,
              child: LinearProgressIndicator(
                value: (run.zoneSecs / goal).clamp(0, 1),
                minHeight: 5,
                color: TimerStyle.workAccent,
                backgroundColor: Colors.white24,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GhostChip extends StatelessWidget {
  const _GhostChip({required this.run});

  final RunSession run;

  @override
  Widget build(BuildContext context) {
    final d = run.ghostDelta;
    if (d == null) return const SizedBox.shrink();
    final ahead = d < 0;
    final secs = d.abs().round();
    final color = ahead ? TimerStyle.workAccent : Colors.orangeAccent;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        key: const Key('ghostDelta'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
        child: Text(
          secs < 2
              ? 'Level with last time'
              : '${ahead ? 'Ahead' : 'Behind'} ${formatDuration(Duration(seconds: secs))}',
          style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// During a run: a small "Walking" label while the app notices walking.
class _WalkingPill extends StatelessWidget {
  const _WalkingPill({required this.run});

  final RunSession run;

  @override
  Widget build(BuildContext context) {
    if (run.paused || !run.autoDetect || run.liveGait != Gait.walk) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: const Key('walkingPill'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFF2A3242), borderRadius: BorderRadius.circular(20)),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmblemIcon(EmblemKind.walk, size: 18, color: Color(0xFFD5D9E2)),
            SizedBox(width: 6),
            Text(
              'Walking',
              style: TextStyle(color: Color(0xFFD5D9E2), fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
