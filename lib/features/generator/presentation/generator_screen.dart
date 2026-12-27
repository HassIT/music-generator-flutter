import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/utils/format_time.dart';
import '../../../shared/widgets/bubble_slider.dart';
import '../../../shared/widgets/dice_button.dart';
import '../../../shared/widgets/gradient_button.dart';
import '../../library/presentation/providers/library_controller.dart';
import '../domain/entities/generate_request.dart';
import 'providers/generator_controller.dart';
import 'providers/generator_state.dart';

const List<({String code, String name})> vocalLanguages = [
  (code: 'en', name: 'Englisch'),
  (code: 'de', name: 'Deutsch'),
  (code: 'fr', name: 'Französisch'),
  (code: 'es', name: 'Spanisch'),
  (code: 'it', name: 'Italienisch'),
  (code: 'pt', name: 'Portugiesisch'),
  (code: 'ja', name: 'Japanisch'),
  (code: 'ko', name: 'Koreanisch'),
  (code: 'zh', name: 'Chinesisch'),
  (code: 'ru', name: 'Russisch'),
];

const TextStyle _fieldLabelStyle = TextStyle(
  color: AppColors.muted,
  fontSize: 12,
  fontWeight: FontWeight.w600,
  letterSpacing: 0.7,
);

const TextStyle _hintStyle = TextStyle(color: AppColors.muted, fontSize: 13);

class GeneratorScreen extends ConsumerStatefulWidget {
  const GeneratorScreen({super.key, this.onOpenConnection});

  final VoidCallback? onOpenConnection;

  @override
  ConsumerState<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends ConsumerState<GeneratorScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _styleController = TextEditingController();
  final TextEditingController _lyricsController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _promptController.dispose();
    _styleController.dispose();
    _lyricsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final genState = ref.watch(generatorControllerProvider);
    final controller = ref.read(generatorControllerProvider.notifier);
    final form = genState.form;
    final library = ref.watch(libraryControllerProvider);

    // Keep text controllers in sync when the state is changed by dice/apply.
    ref.listen<String>(
      generatorControllerProvider.select((state) => state.form.title),
      (_, next) {
        if (_titleController.text != next) _titleController.text = next;
      },
    );
    ref.listen<String>(
      generatorControllerProvider.select((state) => state.form.prompt),
      (_, next) {
        if (_promptController.text != next) _promptController.text = next;
      },
    );
    ref.listen<String>(
      generatorControllerProvider.select((state) => state.form.style),
      (_, next) {
        if (_styleController.text != next) _styleController.text = next;
      },
    );
    ref.listen<String>(
      generatorControllerProvider.select((state) => state.form.lyrics),
      (_, next) {
        if (_lyricsController.text != next) _lyricsController.text = next;
      },
    );
    ref.listen<GenerationPhase>(
      generatorControllerProvider.select((state) => state.phase),
      (previous, next) {
        if (next == GenerationPhase.success && previous != next) {
          unawaited(
            ref
                .read(libraryControllerProvider.notifier)
                .load(showLoading: false),
          );
        }
      },
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _BrandHeader(
                      onOpenConnection: widget.onOpenConnection,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _field(
                            label: 'Titel',
                            diceLabel: 'Zufälligen Titel würfeln',
                            onDice: controller.rollTitle,
                            child: TextField(
                              controller: _titleController,
                              style: const TextStyle(fontSize: 14),
                              decoration: const InputDecoration(
                                hintText: 'optional',
                                hintStyle: _hintStyle,
                              ),
                              onChanged: controller.setTitle,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'Prompt',
                            diceLabel: 'Zufälligen Prompt würfeln',
                            onDice: controller.rollPrompt,
                            child: TextField(
                              controller: _promptController,
                              style: const TextStyle(fontSize: 14),
                              minLines: 2,
                              maxLines: 6,
                              keyboardType: TextInputType.multiline,
                              decoration: const InputDecoration(
                                hintText:
                                    'nächtliche Autofahrt durch eine Neonstadt, langsam und hypnotisch',
                                hintStyle: _hintStyle,
                              ),
                              onChanged: controller.setPrompt,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'Stil',
                            diceLabel: 'Zufälligen Stil würfeln',
                            onDice: controller.rollStyle,
                            child: TextField(
                              controller: _styleController,
                              style: const TextStyle(fontSize: 14),
                              minLines: 1,
                              maxLines: 4,
                              keyboardType: TextInputType.multiline,
                              decoration: const InputDecoration(
                                hintText: 'trip hop, dark, dub bass',
                                hintStyle: _hintStyle,
                              ),
                              onChanged: controller.setStyle,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'Länge',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BubbleSlider(
                                  key: const Key('generator-duration-slider'),
                                  value: form.duration,
                                  min: GenerateRequest.minDurationSeconds,
                                  max: GenerateRequest.maxDurationSeconds,
                                  step: 5,
                                  label: 'Länge',
                                  text: formatTime,
                                  onChanged: controller.setDuration,
                                ),
                                if (form.duration > 300)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Lange Songs brauchen viel Zeit und Speicher.',
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'BPM',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BubbleSlider(
                                  key: const Key('generator-bpm-slider'),
                                  value: form.bpm == 0 ? 50 : form.bpm,
                                  min: 50,
                                  max: 200,
                                  step: 1,
                                  label: 'BPM',
                                  text: (value) => value <= 50
                                      ? 'AUTO'
                                      : value.round().toString(),
                                  smallText: (value) => value <= 50,
                                  onChanged: (value) => controller.setBpm(
                                    value <= 50 ? 0 : value,
                                  ),
                                ),
                                if (form.keyscale.isNotEmpty ||
                                    form.timesignature.isNotEmpty)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          [
                                            if (form.keyscale.isNotEmpty)
                                              'Tonart ${form.keyscale}',
                                            if (form.timesignature.isNotEmpty)
                                              'Takt ${form.timesignature}',
                                          ].join(' · '),
                                          style: const TextStyle(
                                            color: AppColors.gold,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Tonart und Takt auf Auto',
                                        onPressed: controller
                                            .clearKeyscaleAndTimeSignature,
                                        icon: const Icon(
                                          Icons.cancel,
                                          size: 18,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'Iterationen',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BubbleSlider(
                                  key: const Key('generator-steps-slider'),
                                  value: form.inferenceSteps.toDouble(),
                                  min:
                                      GenerateRequest.minInferenceSteps
                                          .toDouble(),
                                  max:
                                      GenerateRequest.maxInferenceSteps
                                          .toDouble(),
                                  step: 5,
                                  label: 'Iterationen',
                                  onChanged: (value) => controller
                                      .setInferenceSteps(value.round()),
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Mehr = langsamer, Standard 80.',
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _field(
                            label: 'Varianz',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BubbleSlider(
                                  key: const Key('generator-temp-slider'),
                                  value: form.lmTemperature,
                                  min: GenerateRequest.minLmTemperature,
                                  max: GenerateRequest.maxLmTemperature,
                                  step: 0.05,
                                  label: 'Varianz',
                                  text: (value) =>
                                      value.toStringAsFixed(2),
                                  onChanged: controller.setLmTemperature,
                                ),
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Niedriger = vorhersehbar, höher = abwechslungsreicher, Standard 0.85.',
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _lyricsSection(form, controller),
                          if (library.folders.folders.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            _field(
                              label: 'Ordner',
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: DropdownButton<String?>(
                                  value: form.folderId,
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  dropdownColor: AppColors.panel,
                                  style: const TextStyle(
                                    color: AppColors.text,
                                    fontSize: 14,
                                  ),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('Unsortiert'),
                                    ),
                                    ...library.folders.folders.map(
                                      (folder) => DropdownMenuItem<String?>(
                                        value: folder.id,
                                        child: Text(folder.name),
                                      ),
                                    ),
                                  ],
                                  onChanged: controller.setFolderId,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _generateBar(genState, controller),
          ],
        ),
      ),
    );
  }

  Widget _lyricsSection(
    GeneratorFormState form,
    GeneratorController controller,
  ) {
    final stateLabel = form.instrumental
        ? '[Instrumental]'
        : form.lyrics.trim().isEmpty
        ? 'automatisch'
        : 'eigene';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('LYRICS', style: _fieldLabelStyle),
            const SizedBox(width: 8),
            Text(
              stateLabel,
              style: TextStyle(
                color: form.instrumental ? AppColors.muted : AppColors.gold,
                fontSize: 11,
              ),
            ),
            const Spacer(),
            DiceButton(
              label: 'Lyrics automatisch schreiben lassen',
              onPressed: controller.setAutoLyrics,
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: true,
                label: Text('Instrumental'),
              ),
              ButtonSegment<bool>(
                value: false,
                label: Text('Mit Gesang'),
              ),
            ],
            selected: <bool>{form.instrumental},
            onSelectionChanged: (selection) =>
                controller.setInstrumental(selection.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              side: WidgetStateProperty.all(
                const BorderSide(color: AppColors.border),
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? AppColors.brand.withValues(alpha: 0.28)
                    : AppColors.bg;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? AppColors.logoText
                    : AppColors.muted;
              }),
            ),
          ),
        ),
        if (!form.instrumental) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('SPRACHE', style: _fieldLabelStyle),
              const Spacer(),
              DropdownButton<String>(
                value: form.vocalLanguage,
                underline: const SizedBox.shrink(),
                dropdownColor: AppColors.panel,
                style: const TextStyle(color: AppColors.text, fontSize: 13),
                items: vocalLanguages
                    .map(
                      (language) => DropdownMenuItem<String>(
                        value: language.code,
                        child: Text(language.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) controller.setVocalLanguage(value);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _lyricsController,
            style: const TextStyle(fontSize: 14),
            minLines: 3,
            maxLines: 12,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              hintText:
                  'Leer lassen: Das Modell schreibt die Lyrics beim Generieren.',
              hintStyle: _hintStyle,
            ),
            onChanged: controller.setLyrics,
          ),
        ],
      ],
    );
  }

  Widget _field({
    required String label,
    String? diceLabel,
    VoidCallback? onDice,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label.toUpperCase(), style: _fieldLabelStyle),
            const Spacer(),
            if (onDice != null)
              DiceButton(
                label: diceLabel ?? 'Würfeln',
                onPressed: onDice,
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }

  Widget _generateBar(GeneratorState genState, GeneratorController controller) {
    final form = genState.form;
    final isPolling = genState.phase == GenerationPhase.polling;
    final isSubmitting = genState.phase == GenerationPhase.submitting;
    final canSubmit = !genState.isBusy && form.hasPromptOrStyle;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.panel,
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isPolling)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          Row(
            children: [
              Expanded(
                child: BubbleSlider(
                  key: const Key('generator-variants-slider'),
                  value: form.variants.toDouble(),
                  min: GenerateRequest.minVariants.toDouble(),
                  max: GenerateRequest.maxVariants.toDouble(),
                  step: 1,
                  label: 'Versionen',
                  onChanged: (value) =>
                      controller.setVariants(value.round()),
                ),
              ),
              const SizedBox(width: 12),
              if (isPolling)
                GradientButton(
                  label: 'ABBRECHEN',
                  onPressed: genState.canCancel ? controller.cancel : null,
                )
              else
                GradientButton(
                  key: const Key('generator-submit-button'),
                  label: 'GENERIEREN',
                  strong: true,
                  onPressed: canSubmit ? controller.submit : null,
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.logoText,
                          ),
                        )
                      : null,
                ),
            ],
          ),
          if (genState.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 16,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      genState.errorMessage!,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (genState.statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                genState.statusMessage!,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          if (genState.canRetry && !genState.isBusy)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextButton.icon(
                key: const Key('generator-retry-button'),
                onPressed: controller.retry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Erneut versuchen'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          if (genState.tracks.isNotEmpty && genState.phase == GenerationPhase.polling) ...[
            const SizedBox(height: 6),
            Text(
              genState.tracks
                  .map((track) => track.displayTitle)
                  .join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({this.onOpenConnection});

  final VoidCallback? onOpenConnection;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF434445), Color(0xFF2B2C2C)],
            ),
            border: Border.all(color: AppColors.border),
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.graphic_eq, color: AppColors.logoText, size: 32),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'MUSIC',
                  style: TextStyle(letterSpacing: 3.7),
                ),
                TextSpan(text: ' '),
                TextSpan(
                  text: 'GENERATOR',
                  style: TextStyle(letterSpacing: 2),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 26,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (onOpenConnection != null)
          IconButton(
            tooltip: 'Verbindung',
            onPressed: onOpenConnection,
            icon: const Icon(Icons.settings_ethernet, color: AppColors.text),
          ),
      ],
    );
  }
}
