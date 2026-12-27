import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Small bordered dice button like the iOS `DiceButton`.
class DiceButton extends StatefulWidget {
  const DiceButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  State<DiceButton> createState() => _DiceButtonState();
}

class _DiceButtonState extends State<DiceButton> {
  int _turns = 0;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.label,
      child: Semantics(
        button: true,
        label: widget.label,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () {
            widget.onPressed();
            setState(() => _turns++);
          },
          child: Container(
            width: 38,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: AnimatedRotation(
              turns: _turns.toDouble(),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
              child: const Icon(
                Icons.casino_outlined,
                size: 18,
                color: AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
