import 'dart:convert';
import '../enrollment/bankid/models.dart';
import '../questionnaires/models.dart';
import '../questionnaires/rules.dart';
import 'study_data.g.dart';

final demoNow = DateTime(2026, 10, 14, 12);

class DemoStudy {
  final ConsentDocument consent;
  final List<QuestionnaireDefinition> forms;
  final String sourceKind;
  DemoStudy(this.consent, this.forms, this.sourceKind);

  factory DemoStudy.generated() {
    final data = jsonObject(
      jsonDecode(utf8.decode(base64Decode(generatedStudyBase64))),
    );
    final forms = (data['questionnaires'] as List)
        .map((item) => QuestionnaireDefinition.fromJson(jsonObject(item)))
        .toList();
    // This extra example exists only in the empty template's demonstration.
    // A seeded study always uses its exported definitions without additions.
    if (data['sourceKind'] == 'template') {
      forms.add(
        const QuestionnaireDefinition(
          QuestionnaireSummary(id: 'demo-text', name: 'Answer format examples'),
          [
            QuestionDefinition(
              id: 'demo-comment',
              text: 'Describe a typical day.',
              type: QuestionType.text,
            ),
            QuestionDefinition(
              id: 'demo-days',
              text: 'How many days per week do you walk outdoors?',
              type: QuestionType.singleChoice,
              options: [
                QuestionOption('0', '0'),
                QuestionOption('1', '1'),
                QuestionOption('2', '2'),
                QuestionOption('3', '3'),
                QuestionOption('4', '4'),
                QuestionOption('5', '5'),
                QuestionOption('6', '6'),
                QuestionOption('7', '7'),
              ],
            ),
            QuestionDefinition(
              id: 'demo-hours',
              text: 'How many hours per day do you sleep?',
              type: QuestionType.integer,
              numberSettings: NumberSettings(min: 0, max: 24, unit: 'hours'),
            ),
          ],
        ),
      );
    }
    for (final form in forms) {
      checkDefinition(form);
    }
    return DemoStudy(
      ConsentDocument.fromJson(jsonObject(data['consent'])),
      forms,
      data['sourceKind'] as String,
    );
  }
}

Object sampleAnswer(QuestionDefinition q) => switch (q.type) {
  QuestionType.text => 'An example answer for this demonstration.',
  QuestionType.integer => 0.clamp(
    q.numberSettings.min ?? -9007199254740991,
    q.numberSettings.max ?? 9007199254740991,
  ),
  QuestionType.singleChoice => q.options.first.value,
  QuestionType.date => q.dateSettings.monthOnly ? '2025-06' : '2025-06-15',
};

Map<String, Object?> completeSampleAnswers(
  QuestionnaireDefinition form,
  String gender, [
  Map<String, Object?> initial = const {},
]) {
  final answers = Map<String, Object?>.of(initial);
  final participant = ParticipantContext('demo-participant', gender);
  while (true) {
    final next = visibleQuestions(
      form,
      answers,
      participant,
    ).where((question) => isUnanswered(answers[question.id])).firstOrNull;
    if (next == null) return answers;
    answers[next.id] = sampleAnswer(next);
  }
}

/// Establish only the ancestors needed to make a question visible. Normal
/// visibility/validation rules remain authoritative, including audience checks.
({Map<String, Object?> answers, String gender}) questionContext(
  QuestionnaireDefinition form,
  QuestionDefinition target,
) {
  final byId = {for (final q in form.questions) q.id: q};
  final answers = <String, Object?>{};
  final audiences = <String>{};
  void include(QuestionDefinition q) {
    if (q.audience != 'all' && q.audience.isNotEmpty) audiences.add(q.audience);
    if (q.dependency.isEmpty) return;
    final parent = byId[q.dependency]!;
    include(parent);
    answers[parent.id] = q.dependencyValue is List
        ? (q.dependencyValue as List).first
        : q.dependencyValue;
  }

  include(target);
  if (audiences.length > 1) {
    throw StateError(
      'Question ${target.id} has conflicting ancestor audiences.',
    );
  }
  final gender = audiences.isEmpty ? 'female' : audiences.single;
  final participant = ParticipantContext('demo-participant', gender);
  if (!visibleQuestions(
        form,
        answers,
        participant,
      ).any((q) => q.id == target.id) ||
      validateAnswers(form, answers, participant, now: demoNow).isNotEmpty) {
    throw StateError('No valid preview context for ${target.id}.');
  }
  return (answers: answers, gender: gender);
}
