import 'package:flutter_test/flutter_test.dart';
import 'package:research_steps_template/demo/data.dart';
import 'package:research_steps_template/questionnaires/models.dart';
import 'package:research_steps_template/questionnaires/rules.dart';
import 'package:research_steps_template/questionnaires/scoliosis.dart';

void main() {
  final form = DemoStudy.generated().forms.singleWhere(
    (f) => f.summary.id == scoliosisQuestionnaireId,
  );
  final now = DateTime(2026, 10, 26);
  const female = ParticipantContext('participant', 'female');
  const male = ParticipantContext('participant', 'male');
  test('training choices and brace hours match the study requirements', () {
    for (final id in [
      'scoliquestion05',
      'scoliquestion06',
      'scoliquestion07',
      'scoliquestion08',
    ]) {
      final question = form.questions.singleWhere((q) => q.id == id);
      expect(question.type, QuestionType.singleChoice);
      expect(question.options.map((o) => o.label), [
        'Aldrig / sällan',
        '1 gång i veckan',
        '2–3 gånger i veckan',
        '4–5 gånger i veckan',
        '6 eller fler gånger i veckan',
      ]);
    }
    for (final id in ['scoliquestion11', 'scoliquestion13']) {
      final question = form.questions.singleWhere((q) => q.id == id);
      expect(validateValue(question, 0, now), isNull);
      expect(validateValue(question, 24, now), isNull);
      expect(validateValue(question, -1, now), isNotNull);
      expect(validateValue(question, 25, now), isNotNull);
    }
  });
  test(
    'weekly brace questions offer exactly the choices zero through seven',
    () {
      for (final id in ['scoliquestion10', 'scoliquestion12']) {
        final question = form.questions.singleWhere((q) => q.id == id);
        expect(question.type, QuestionType.singleChoice);
        expect(
          question.options.map((o) => o.value),
          List.generate(8, (i) => '$i'),
        );
        expect(validateValue(question, '0', now), isNull);
        expect(validateValue(question, '7', now), isNull);
        expect(validateValue(question, '8', now), isNotNull);
        expect(validateValue(question, 0, now), isNotNull);
      }
    },
  );
  test('all treatment branches preserve the supplied instrument', () {
    expect(form.questions.length, 13);
    for (final treatment in ['surgery', 'full_time', 'night']) {
      final dateKey = treatment == 'surgery'
          ? surgeryDateQuestionId
          : braceDateQuestionId;
      final answers = <String, Object?>{
        treatmentQuestionId: treatment,
        dateKey: '2025-04-15',
        'scoliquestion01': '2018-01',
        'scoliquestion09': 'under_1h',
        if (treatment == 'surgery') ...{
          'scoliquestion05': 'rarely',
          'scoliquestion06': 'rarely',
        },
        if (treatment != 'surgery') ...{
          'scoliquestion07': 'rarely',
          'scoliquestion08': 'rarely',
        },
        if (treatment == 'full_time') ...{
          'scoliquestion10': '0',
          'scoliquestion11': 0,
        },
        if (treatment == 'night') ...{
          'scoliquestion12': '0',
          'scoliquestion13': 0,
        },
      };
      expect(validateAnswers(form, answers, female, now: now), isEmpty);
      final ids = visibleQuestions(
        form,
        answers,
        female,
      ).map((q) => q.id).toSet();
      expect(ids.length, treatment == 'surgery' ? 6 : 8);
      expect(ids.contains('scoliquestion01'), true);
      expect(visibleQuestions(form, answers, male).length, ids.length - 1);
      expect(
        ids.contains(
          treatment == 'surgery' ? braceDateQuestionId : surgeryDateQuestionId,
        ),
        false,
      );
    }
  });
  test(
    'all visible questions are required, including the matching treatment date',
    () {
      expect(
        validateAnswers(form, {}, female, now: now).keys,
        contains(treatmentQuestionId),
      );
      expect(
        validateAnswers(
          form,
          {treatmentQuestionId: 'night'},
          female,
          now: now,
        ).keys,
        contains(braceDateQuestionId),
      );
      expect(
        validateTreatment({
          treatmentQuestionId: 'surgery',
          surgeryDateQuestionId: '2025-02-30',
        }, now),
        isNotEmpty,
      );
      expect(
        validateTreatment({
          treatmentQuestionId: 'surgery',
          surgeryDateQuestionId: '2027-01-01',
        }, now),
        isNotEmpty,
      );
      final previous = <String, Object?>{
        treatmentQuestionId: 'surgery',
        surgeryDateQuestionId: '2025-04-15',
        'scoliquestion05': 3,
      };
      final changed = removeHiddenAnswers(form, {
        ...previous,
        treatmentQuestionId: 'night',
      }, female);
      expect(changed.containsKey(surgeryDateQuestionId), false);
      expect(changed.containsKey('scoliquestion05'), false);
      expect(
        validateAnswers(form, changed, female, now: now).keys,
        contains(braceDateQuestionId),
      );
    },
  );
}
