import 'package:mirea_career/data/academic_group.dart';
import 'package:mirea_career/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'widget_smoke_test.dart' as fixture;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirea_career/data/local_store.dart';
import 'package:mirea_career/data/models.dart';
import 'package:mirea_career/data/audience.dart';
import 'package:mirea_career/screens/form/form_view.dart';
import 'package:mirea_career/core/widgets/post_card.dart';
import 'package:mirea_career/state/feed_filters.dart';
import 'package:mirea_career/data/content_type.dart';
import 'package:mirea_career/data/interest_option.dart';

void main() {
  test('Offline group lookup uses the saved directory across cohorts', () async {
    final c = await fixture.container(profile: const StudentProfile(completed:true));
    addTearDown(c.dispose);
    final store = c.read(localStoreProvider);
    await store.cacheGroups([{'name':'БИСО','institute_code':'IKB','department':'КБ','direction':'ИБ','level_code':'specialist'}]);
    final profile = c.read(profileProvider.notifier);
    expect(await profile.setGroup('бисо-02-23'), isTrue);
    expect(store.profile.institute,'ikb');
    expect(store.profile.direction,'ИБ');
    expect(await profile.setGroup('БИСО-01-25'), isTrue);
    expect(store.profile.level,'specialist');
    await profile.setGroup('');
    expect(store.profile.direction,isNull);
  });
  test('Interest categories group choices without changing stored titles', () {
    final grouped = groupInterests(const [
      InterestOption('Разработка', 'Технологии'),
      InterestOption('Карьера', 'Работа'),
      InterestOption('Наука', 'Технологии'),
    ]);
    expect(grouped['Технологии'], ['Разработка', 'Наука']);
    expect(grouped['Работа'], ['Карьера']);
  });
  test('Hidden type remains in its section for existing publications', () {
    const types = [ContentType(code:'fair', title:'Ярмарка', section:'career', isActive:false)];
    expect(sectionContentTypes(types, 'career'), contains('fair'));
    expect(activeSectionTypes(types, 'career'), isEmpty);
  });
  test('Form expiration uses the exact server deadline', () {
    final expired = FormDefinition(id:'expired', title:'Опрос', definition: const {'steps':[]},
      endDate: DateTime.now().subtract(const Duration(minutes: 1)));
    final active = FormDefinition(id:'active', title:'Опрос', definition: const {'steps':[]},
      endDate: DateTime.now().add(const Duration(minutes: 1)));
    expect(expired.isExpired, isTrue);
    expect(active.isExpired, isFalse);
    expect(const StudentProfile(gender:'female').hasAnswers, isTrue);
  });
  test('Personalized order survives client filters', () {
    final posts = [
      Post(id:'relevant', organizationId:'o', title:'Relevant', description:'', type:'event', format:'online', status:'published', startDate:DateTime(2027, 5, 1)),
      Post(id:'other', organizationId:'o', title:'Other', description:'', type:'event', format:'offline', status:'published', startDate:DateTime(2027, 1, 1)),
    ];
    final filtered = applyFilters(posts, const FeedFilters(), now: DateTime(2026), preserveOrder: true);
    expect(filtered.map((p) => p.id), ['relevant', 'other']);
  });
  test('Academic year and semester roll over at September and February', () {
    expect(StudentProfile.courseFromGroup('БИСО-02-23', now: DateTime(2026,12,7)), 4);
    expect(StudentProfile.semesterFromGroup('БИСО-02-23', now: DateTime(2026,12,7)), 7);
    expect(StudentProfile.courseFromGroup('БИСО-02-23', now: DateTime(2026,8,31)), 3);
    expect(StudentProfile.semesterFromGroup('БИСО-02-23', now: DateTime(2027,1,1)), 8);
    final code = AcademicGroup.fromJson({'name':'БИСО','institute_code':'IKB','direction':'ИБ'});
    expect(AcademicGroup.resolve([code], 'бисо–09–25')?.direction, 'ИБ');
    expect(AcademicGroup.resolve([code], 'БИСОА-09-25'), isNull);
    expect(StudentProfile.semesterFromGroup('БИСО-02-23', now: DateTime(2027,2,1)), 8);
    expect(StudentProfile.courseFromGroup('bad'), isNull);
    expect(StudentProfile.courseFromGroup('БИСО-02-29', now: DateTime(2026)), isNull);
  });
  test('Profile demographics survive local serialization', () {
    const p = StudentProfile(fullName:'Student', birthDate:'2004-05-09', gender:'female');
    final restored = StudentProfile.fromJson(p.toJson());
    expect(restored.birthDate, p.birthDate);
    expect(restored.copyWith(tags:['science']).gender, 'female');
    expect(restored.copyWith(clearBirthDate:true).birthDate, isNull);
  });
  test('Audience uses OR within each dimension and AND between dimensions', () {
    const p = StudentProfile(group:'БИСО-02-23', institute:'ikb');
    expect(matchesAudience({'groups':['БИСО-01-23','БИСО-02-23'], 'institutes':['ikb']},p), true);
    expect(matchesAudience({'groups':['БИСО-01-23']},p), false);
    expect(matchesAudience({'departments':['КБ-1']},p), true);
  });
  test('Cached posts and counter updates retain organization and form lifecycle', () {
    final post = Post.tryParse({'id':'p','title':'Event','organization':'org', 'form':'f',
      'expand':{'organization':{'id':'org','name':'ИКБ','type':'university_dept'},
      'form':{'id':'f','title':'Form','definition':{'steps':[]},'kind':'anon_survey','status':'closed','one_response_per_device':true}}})!;
    final cached = Post.tryParse(post.toJson())!;
    expect(cached.organizationName,'ИКБ');
    final updated = cached.copyWith(viewsCount:42);
    expect(updated.form!.isClosed,true);
    expect(updated.form!.isAnonSurvey,true);
    expect(updated.form!.oneResponsePerDevice,true);
  });
  testWidgets('Semantic prefill remains visible, editable and uses independent question ids', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FormView(
      form: const FormDefinition(id:'f',title:'Registration', definition:{'steps':[
        {'id':'random-id','content':[{'text':'Ваше ФИО'}],'isMandatory':true,'answerFormat':{'type':'text','profileField':'fio'}}]}),
      studentPrefill: const {'fio':'Тестовый студент'}, onSubmit: (_) {},
    ))));
    expect(find.text('Тестовый студент'),findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Другой ответ');
    expect(find.text('Другой ответ'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Long feed cards fit a narrow screen with large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320,700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container=await fixture.container(profile:const StudentProfile(completed:true));
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container:container,child:MaterialApp(home: MediaQuery(data: const MediaQueryData(
      size:Size(320,700), textScaler:TextScaler.linear(1.5)), child: Scaffold(body: ListView(children:[
        PostCard(post: const Post(id:'p',organizationId:'o',title:'Карьерный день института кибербезопасности и цифровых технологий',
          description:'',type:'event',format:'offline',status:'published',organizationName:'РТУ МИРЭА'),onTap:(){}),
      ]))))));
    expect(tester.takeException(),isNull);
  });
}
