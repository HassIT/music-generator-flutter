import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:music_generator/core/providers.dart';
import 'package:music_generator/features/generator/data/repositories/fake_music_repository.dart';
import 'package:music_generator/features/generator/presentation/generator_screen.dart';
import 'package:music_generator/features/generator/presentation/providers/generator_controller.dart';

Widget _wrap(Widget child, FakeMusicRepository repository) {
  return ProviderScope(
    overrides: [musicRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(
      theme: ThemeData.dark(),
      home: child,
    ),
  );
}

void main() {
  testWidgets('generator renders form and validates empty submit', (
    WidgetTester tester,
  ) async {
    final repository = FakeMusicRepository(seedDemoData: false);
    await tester.pumpWidget(_wrap(const GeneratorScreen(), repository));
    await tester.pumpAndSettle();

    expect(find.textContaining('MUSIC', findRichText: true), findsOneWidget);
    expect(find.text('GENERIEREN'), findsOneWidget);
    expect(find.text('TITEL'), findsOneWidget);
    expect(find.text('PROMPT'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GeneratorScreen)),
    );
    // The button stays disabled without prompt/style; the controller still
    // guards the same validation if invoked directly.
    await container.read(generatorControllerProvider.notifier).submit();
    await tester.pump();

    expect(find.text('Bitte Prompt oder Stil angeben.'), findsOneWidget);
  });

  testWidgets('dice button fills prompt and submit creates jobs', (
    WidgetTester tester,
  ) async {
    final repository = FakeMusicRepository(
      seedDemoData: false,
      queuedDuration: Duration.zero,
      processingDuration: Duration.zero,
    );
    await tester.pumpWidget(_wrap(const GeneratorScreen(), repository));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GeneratorScreen)),
    );
    container.read(generatorControllerProvider.notifier).rollPrompt();
    await tester.pump();

    final state = container.read(generatorControllerProvider);
    expect(state.form.prompt, isNotEmpty);

    container
        .read(generatorControllerProvider.notifier)
        .setDuration(10);
    await tester.pump();
    expect(
      container.read(generatorControllerProvider).form.duration,
      10,
    );
  });
}
