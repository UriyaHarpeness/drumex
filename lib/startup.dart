import 'package:material_ui/material_ui.dart';

/// One piece of work done while the app starts.
class StartupStep {
  final String label;
  final Future<void> Function() run;

  const StartupStep(this.label, this.run);
}

/// Runs [steps] in order, reporting how far along it is.
class Startup extends ChangeNotifier {
  final List<StartupStep> steps;
  int _finished = 0;

  Startup(this.steps);

  /// Completes when every step has run; fails with the first step that fails.
  late final Future<void> done = _run();

  Future<void> _run() async {
    for (final step in steps) {
      await step.run();
      _finished++;
      notifyListeners();
    }
  }

  double get progress => steps.isEmpty ? 1 : _finished / steps.length;

  String get label => _finished < steps.length ? steps[_finished].label : 'Ready';
}

/// The app's name and icon, with a progress bar over [startup].
class StartupScreen extends StatelessWidget {
  final Startup? startup;

  const StartupScreen({super.key, this.startup});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/images/icon.png', width: 128, height: 128, filterQuality: FilterQuality.medium),
            const SizedBox(height: 16),
            Text('DrumEx', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 24),
            ListenableBuilder(
              listenable: startup ?? const AlwaysStoppedAnimation(0),
              builder: (context, _) => Column(
                children: [
                  SizedBox(
                    width: 240,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: startup?.progress ?? 0),
                      duration: const Duration(milliseconds: 200),
                      builder: (context, value, _) =>
                          LinearProgressIndicator(value: value, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(startup?.label ?? '', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
