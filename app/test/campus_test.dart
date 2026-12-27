import 'package:qr_flutter/qr_flutter.dart';
import 'package:mirea_career/screens/form/participation_screen.dart';
import 'package:flutter/material.dart';
import 'package:mirea_career/screens/form/form_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirea_career/data/form_history.dart';
import 'package:mirea_career/data/models.dart';
import 'package:mirea_career/data/local_store.dart';
import 'package:mirea_career/screens/root_shell.dart';
import 'package:mirea_career/state/feed_filters.dart';

import 'widget_smoke_test.dart' as fixture;

FormSubmission entry(
  String form, {
  String? kind,
  String post = '',
  bool registered = false,
}) => FormSubmission(
  formId: form,
  formTitle: form,
  postId: post,
  postTitle: post,
  kind: kind,
  submittedAt: DateTime(2026, 1),
  registered: registered,
  eventDate: DateTime(2035, 5, 14),
);

void main() {
  test(
    'Forms route to dedicated collections, cancelled tickets free the post',
    () async {
      for (final pair in {
        'registration': 'registrations',
        'application': 'applications',
        'survey': 'survey_answers',
        'anon_survey': 'survey_answers',
      }.entries) {
        final form = FormDefinition.tryParse({
          'kind': pair.key,
          'id': 'id',
          'title': 'Example',
          'definition': {'steps': []},
        })!;
        expect(form.responseCollection, pair.value);
      }
      final row = FormSubmission.tryParse({
        ...entry(
          'reg',
          kind: 'registration',
          registered: true,
          post: 'event',
        ).toJson(),
        'entryId': 'abc',
        'state': 'confirmed',
        'ticket': '123',
        'receipt': 'private',
      })!;
      final store = FormHistoryStore.inMemory([row]);
      expect(store.hasForPost('event'), isTrue);
      await store.add(
        FormSubmission.tryParse({...row.toJson(), 'state': 'cancelled'})!,
      );
      expect(store.hasForPost('event'), isFalse);
      expect(store.all.single.cancelled, isTrue);
    },
  );

  testWidgets(
    'Only a confirmed registration displays the ticket and cancellation control',
    (tester) async {
      final c = await fixture.container(
        profile: const StudentProfile(completed: true),
      );
      addTearDown(c.dispose);
      for (final state in [
        'confirmed',
        'attended',
        'cancelled',
        'approved',
        'rejected',
      ]) {
        final reg = !['approved', 'rejected'].contains(state);
        final row = FormSubmission.tryParse({
          ...entry(
            'form',
            kind: reg ? 'registration' : 'application',
            registered: reg,
            post: 'event',
          ).toJson(),
          'entryId': 'abc',
          'state': state,
          'ticket': reg ? 'public' : '',
          'receipt': 'private',
          'comment': reg ? '' : 'Решение',
        })!;
        await tester.pumpWidget(
          fixture.wrap(
            c,
            ParticipationScreen(
              key: ValueKey(state),
              entry: row,
              justSubmitted: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(row.statusLabel), findsOneWidget);
        expect(
          find.byType(QrImageView),
          state == 'confirmed' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Отменить регистрацию'),
          state == 'confirmed' ? findsOneWidget : findsNothing,
        );
        if (!reg) expect(find.text('Решение'), findsOneWidget);
      }
    },
  );

  test('Legacy polls, anonymous answers and applications have separate history keys', () async {
    final store = FormHistoryStore.inMemory([
      entry('first'),
      entry('second', kind: 'anon_survey'),
      entry('apply', post: 'event'),
    ]);
    await store.add(entry('first', kind: 'survey'));
    expect(store.all, hasLength(3));
    expect(store.forPost('event')!.isSurvey, isFalse);
    expect(store.forForm('second')!.isSurvey, isTrue);
    final ticket = FormSubmission.tryParse(
      entry(
        'pass',
        kind: 'application',
        post: 'post',
        registered: true,
      ).toJson(),
    )!;
    expect(ticket.registered, isTrue);
    expect(ticket.isPast(DateTime(2035, 5, 14, 15)), isFalse);
    expect(ticket.isPast(DateTime(2035, 5, 15)), isTrue);
  });
  test('Post cache keeps registration distinct from end of event', () {
    final p = Post.tryParse(
      fixture.samplePost(
        endDate: DateTime(2035, 1, 7),
        form: {
          'id': 'pass',
          'kind': 'application',
          'title': 'Билет',
          'instant_registration': true,
          'end_date': '2035-01-03',
          'definition': {'steps': []},
        },
      ),
    )!;
    final cached = Post.tryParse(p.toJson())!;
    expect(cached.form!.instantRegistration, isTrue);
    expect(cached.deadline, DateTime(2035, 1, 3));
    expect(cached.endDate, DateTime(2035, 1, 7));
  });
  test('Search includes Russian category names and word variants', () {
    final p = Post.tryParse(
      fixture.samplePost(type: 'internship', title: 'Хакатон в ИКБ'),
    )!;
    expect(
      applyFilters([p], const FeedFilters(query: 'стажировки хакатоны')),
      hasLength(1),
    );
  });
  testWidgets(
    'Only registered events get tickets and answers open separately',
    (tester) async {
      final c = await fixture.container(
        profile: const StudentProfile(completed: true),
        formSubmissions: [
          entry('review', kind: 'application', post: 'На рассмотрении'),
          entry(
            'Билет',
            kind: 'application',
            post: 'Концерт',
            registered: true,
          ),
          entry('Мнение', kind: 'survey'),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(fixture.wrap(c, const RootShell()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Моё'));
      await tester.pumpAndSettle();
      expect(find.text('Концерт'), findsOneWidget);
      expect(find.text('На рассмотрении'), findsOneWidget);
      expect(find.text('Все · 1'), findsOneWidget);
      await tester.ensureVisible(find.text('Пройденные опросы'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Пройденные опросы'));
      await tester.pumpAndSettle();
      expect(find.text('Мнение'), findsOneWidget);
      expect(find.text('Концерт'), findsNothing);
      expect(find.text('На рассмотрении'), findsNothing);
    },
  );

  testWidgets(
    'Unpinned search filters real posts and the dock returns to Mine',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await fixture.container(
        profile: const StudentProfile(completed: true),
        cache: [
          fixture.samplePost(
            id: 'event',
            title: 'Турнир',
            tags: const ['спорт'],
            startDate: DateTime(2035, 5, 16),
          ),
          fixture.samplePost(
            id: 'job',
            title: 'Аналитик',
            type: 'vacancy',
            endDate: DateTime(2035, 5, 15),
          ),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(fixture.wrap(c, const RootShell()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('По дням'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Аналитик')).dy,
        lessThan(tester.getTopLeft(find.text('Турнир')).dy),
      );
      await tester.tap(find.text('Все предложения'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Спорт'));
      await tester.pumpAndSettle();
      expect(find.text('Турнир'), findsOneWidget);
      expect(find.text('Аналитик'), findsNothing);
      await tester.tap(find.text('Моё'));
      await tester.pumpAndSettle();
      expect(find.text('Закладки'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Completed one-response poll shows local answers instead of another submit',
    (tester) async {
      final c = await fixture.container(
        profile: const StudentProfile(completed: true),
        formSubmissions: [
          FormSubmission(
            formId: 'only',
            formTitle: 'Голосование',
            postId: '',
            postTitle: '',
            submittedAt: DateTime(2026),
            kind: 'survey',
            answers: const {'q': 'Суббота'},
          ),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        fixture.wrap(
          c,
          const FormScreen(
            form: FormDefinition(
              id: 'only',
              title: 'Голосование',
              kind: 'survey',
              oneResponsePerDevice: true,
              definition: {'steps': []},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Суббота'), findsOneWidget);
      expect(find.text('Отправить ответы'), findsNothing);
    },
  );
}
