import 'package:mirea_career/core/widgets/survey_card.dart';
import 'package:mirea_career/data/app_http_client.dart';
import 'package:mirea_career/core/widgets/post_card.dart';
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
  testWidgets('Фоновая иллюстрация опроса не меняет высоту карточки', (
    tester,
  ) async {
    final c = await fixture.container(
      profile: const StudentProfile(completed: true),
    );
    addTearDown(c.dispose);
    for (final brightness in Brightness.values) {
      double? height;
      for (final url in [null, 'https://example.test/cover.png']) {
        await tester.pumpWidget(
          fixture.wrap(
            c,
            Scaffold(
              body: Theme(
                data: ThemeData(brightness: brightness),
                child: SizedBox(
                  width: 320,
                  child: SurveyCard(
                    form: FormDefinition(
                      id: 'survey',
                      title: 'Как улучшить ленту?',
                      definition: const {},
                      kind: 'survey',
                      imageUrl: url,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final size = tester.getSize(find.byType(SurveyCard));
        height ??= size.height;
        expect(size.height, height);
        if (url == null) {
          expect(find.byType(AppNetworkImage), findsNothing);
        } else {
          expect(tester.getSize(find.byType(AppNetworkImage)), size);
          expect(
            tester.widget<Text>(find.text('Как улучшить ленту?')).style?.color,
            Colors.white,
          );
        }
      }
    }
  });

  testWidgets(
    'A full event hides registration fields and allows a seat check',
    (tester) async {
      final c = await fixture.container();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        fixture.wrap(
          c,
          const FormScreen(
            form: FormDefinition(
              id: 'sold-out',
              kind: 'registration',
              title: 'Турнир',
              definition: {'steps': []},
            ),
            postId: 'event',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Свободных мест нет'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Проверить места'));
      await tester.pumpAndSettle();
      expect(find.text('Свободных мест пока нет'), findsOneWidget);
    },
  );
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
      for (final scenario in [
        'plain',
        'confirmed',
        'attended',
        'cancelled',
        'approved',
        'rejected',
      ]) {
        final state = scenario == 'plain' ? 'confirmed' : scenario;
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
          'ticket': reg && scenario != 'plain' ? 'public' : '',
          'receipt': 'private',
          'comment': reg ? '' : 'Решение',
        })!;
        await tester.pumpWidget(
          fixture.wrap(
            c,
            ParticipationScreen(
              key: ValueKey(scenario),
              entry: row,
              justSubmitted: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(row.statusLabel), findsOneWidget);
        expect(
          find.byType(QrImageView),
          scenario == 'confirmed' ? findsOneWidget : findsNothing,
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
  testWidgets('Заголовки с фото и иллюстрацией выровнены', (tester) async {
    final c = await fixture.container(
      profile: const StudentProfile(completed: true),
    );
    addTearDown(c.dispose);
    final photo = Post.tryParse(
      fixture.samplePost(title: 'Фото', gallery: ['cover.jpg']),
    )!;
    final art = Post.tryParse(fixture.samplePost(title: 'Иллюстрация'))!;
    expect(photo.photos, isNotEmpty);
    expect(art.photos, isEmpty);
    await tester.pumpWidget(
      fixture.wrap(
        c,
        Scaffold(
          body: Column(
            children: [
              PostCard(post: photo, onTap: () {}),
              PostCard(post: art, onTap: () {}),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text(photo.title)).dx,
      tester.getTopLeft(find.text(art.title)).dx,
    );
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
      expect(find.text('Открыть поиск'), findsOneWidget);
      expect(find.text('Все · 0'), findsNothing);
      expect(find.text('Мои заявки'), findsNothing);
      await tester.tap(find.text('Открыть поиск'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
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
