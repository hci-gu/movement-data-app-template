import 'package:flutter/cupertino.dart';
import '../models.dart';
import '../../ui/theme.dart';

class ChoiceQuestionField extends StatelessWidget {
  final QuestionDefinition question;
  final Object? value;
  final bool readOnly;
  final ValueChanged<Object?> onChanged;
  const ChoiceQuestionField({
    super.key,
    required this.question,
    required this.value,
    required this.onChanged,
    this.readOnly = false,
  });
  @override
  Widget build(BuildContext context) {
    final number = value is num ? value as num : null;
    final legacyNumber = readOnly && number != null
        ? number.isFinite && number == number.truncateToDouble()
              ? number.toInt().toString()
              : number.toString()
        : null;
    final selected = legacyNumber ?? value;
    final legacyUnlisted =
        legacyNumber != null &&
        !question.options.any((option) => option.value == legacyNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final option in question.options)
          Semantics(
            selected: selected == option.value,
            inMutuallyExclusiveGroup: true,
            child: CupertinoButton(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(vertical: 12),
              onPressed: readOnly ? null : () => onChanged(option.value),
              child: Row(
                children: [
                  Icon(
                    selected == option.value
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                    color: readOnly ? AppTheme.ocean : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      option.label,
                      style: readOnly ? AppTheme.body : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (value != null && !readOnly)
          CupertinoButton(
            onPressed: () => onChanged(null),
            child: const Text('Rensa val'),
          ),
        if (value == null && readOnly) const Text('Ej besvarad'),
        if (legacyUnlisted)
          Text('Sparat svar: $legacyNumber', style: AppTheme.body),
      ],
    );
  }
}
