import 'dart:convert';

import 'app_http_client.dart';
import 'form_history.dart';
import 'local_store.dart';
import 'models.dart';
import 'academic_group.dart';
import 'audience.dart';
import 'content_type.dart';
import 'interest_option.dart';

/// Доступ к данным через PocketBase REST API.
///
/// Анонимный доступ: API rules на стороне PocketBase отдают только
/// published посты и активные баннеры. Авторизация не нужна для чтения.
class PostsRepo {
  PostsRepo(this._baseUrl);

  /// Репозиторий без сети: все запросы возвращают пустые списки.
  PostsRepo.offline() : _baseUrl = '';

  final String _baseUrl;

  bool get isOffline => _baseUrl.isEmpty;

  Future<List<ContentType>> fetchContentTypes() async {
    if (isOffline) return fallbackContentTypes();
    try {
      final result = <ContentType>[];
      var page = 1;
      var totalPages = 1;
      do {
        final bytes = await AppHttpClient.instance.fetchBytes(
          '$_baseUrl/api/collections/content_types/records?sort=sort_order,code&perPage=200&page=$page',
        );
        if (bytes == null) return fallbackContentTypes();
        final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        totalPages = (data['totalPages'] as num?)?.toInt() ?? 1;
        result.addAll(
          (data['items'] as List? ?? const [])
              .map(ContentType.tryParse)
              .whereType<ContentType>(),
        );
        page++;
      } while (page <= totalPages);
      return result.isEmpty ? fallbackContentTypes() : result;
    } catch (_) {
      return fallbackContentTypes();
    }
  }

  Future<AcademicGroup?> fetchAcademicGroup(String name) async {
    final normalized = AcademicGroup.normalize(name);
    if (isOffline || !RegExp(r'^[А-ЯA-Z0-9-]{3,30}$').hasMatch(normalized)) {
      return null;
    }
    final filter = Uri.encodeComponent('name="$normalized" && is_active=true');
    final bytes = await AppHttpClient.instance.fetchBytes(
      '$_baseUrl/api/collections/academic_groups/records?filter=$filter&perPage=1',
    );
    if (bytes == null) return null;
    final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final items = data['items'] as List? ?? [];
    return items.isEmpty
        ? null
        : AcademicGroup.fromJson(Map<String, dynamic>.from(items.first as Map));
  }

  /// Лента главной: вкладка + поиск + типы, всё фильтруется на сервере.
  ///
  /// Запрашивает все страницы до сортировки рекомендаций, чтобы учитывать
  /// материалы за пределами первой страницы и не передавать профиль серверу.
  Future<List<Post>> fetchFeed({
    String tab = 'foryou',
    String query = '',
    Set<String> types = const {},
    bool showArchived = false,
    StudentProfile? profile,
  }) async {
    if (isOffline) return const [];

    final filters = <String>['status="published"', 'published_at<=@now'];

    // Архив: end_date < now, иначе: end_date >= now или пусто.
    // @now БЕЗ кавычек — иначе PocketBase сравнивает как строку.
    if (showArchived) {
      filters.add('end_date<@now');
    } else {
      filters.add('(end_date>@now||end_date="")');
    }

    // Вкладка «Опросы» — карточки типа survey (опросы от вуза).
    // Вкладки «От вуза»/«Партнёры» убраны вместе с профилями организаций:
    // организатора указывает админ, источник больше не режет ленту.
    if (tab == 'survey') {
      filters.add('type="survey"');
    }

    if (types.isNotEmpty) {
      // Проверено на живом API: multiple ?= с запятой НЕ работает,
      // работает только OR из отдельных условий.
      filters.add(
        '(${types.map((t) => 'type="${t.replaceAll('"', '')}"').join(' || ')})',
      );
    }

    final q = query.trim();
    if (q.isNotEmpty) {
      final e = q.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
      filters.add('(title~"$e" || description~"$e" || organization.name~"$e")');
    }

    final filterStr = filters.join('&&');
    final url =
        '$_baseUrl/api/collections/posts/records'
        '?filter=${Uri.encodeComponent(filterStr)}'
        '&expand=organization,form'
        '&sort=-published_at,-id'
        '&perPage=200';
    try {
      final postsById = <String, Post>{};
      var page = 1;
      var totalPages = 1;
      do {
        final bytes = await AppHttpClient.instance.fetchBytes(
          '$url&page=$page',
        );
        if (bytes == null) throw StateError('Лента недоступна');
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        totalPages = (json['totalPages'] as num?)?.toInt() ?? 1;
        final items = json['items'] as List<dynamic>? ?? [];
        for (final post in items.map(_parsePost).whereType<Post>()) {
          postsById[post.id] = post;
        }
        page++;
      } while (page <= totalPages);
      var posts = postsById.values.toList();

      if (tab == 'foryou' && profile != null) {
        posts = _sortForYou(posts, profile);
      }
      // Приоритетные — вверх списка везде, КРОМЕ архива.
      if (!showArchived) {
        posts = _priorityFirst(posts);
      }
      return posts;
    } catch (_) {
      rethrow;
    }
  }

  /// Посты одной организации: для её страницы профиля.
  ///
  /// Актуальные и приоритетные сверху — как в ленте.
  Future<List<Post>> fetchPosts({String? organizationId}) async {
    if (isOffline) return const [];

    final filters = <String>[
      'status="published"',
      'published_at<=@now',
      // только актуальные: страница организации — не архив
      '(end_date>@now||end_date="")',
      if (organizationId != null) 'organization="$organizationId"',
    ];

    final filterStr = filters.join('&&');
    final url =
        '$_baseUrl/api/collections/posts/records'
        '?filter=${Uri.encodeComponent(filterStr)}'
        '&expand=organization,form'
        '&sort=-published_at'
        '&perPage=100';

    final bytes = await AppHttpClient.instance.fetchBytes(url);
    if (bytes == null) return const [];

    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final items = json['items'] as List<dynamic>? ?? [];
      return _priorityFirst(items.map(_parsePost).whereType<Post>().toList());
    } catch (_) {
      return const [];
    }
  }

  /// Список организаций: отдельный запрос, а не сборка из ленты.
  ///
  /// hidden и system не показываем: hidden — служебная маскировка,
  /// system («Администрация проекта») — техническая организация консоли.
  Future<List<Organization>> fetchOrganizations() async {
    if (isOffline) return const [];

    final filter = Uri.encodeComponent('(type!="hidden" && type!="system")');
    final url =
        '$_baseUrl/api/collections/organizations/records'
        '?filter=$filter'
        '&sort=name'
        '&perPage=100';

    final bytes = await AppHttpClient.instance.fetchBytes(url);
    if (bytes == null) return const [];

    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final items = json['items'] as List<dynamic>? ?? [];
      return items
          .map((e) {
            if (e is! Map) return null;
            final org = Organization.tryParse(e);
            if (org == null) return null;
            // logo_url из прямой выборки — имя файла, не полный URL
            final logo = e['logo_url'];
            if (org.logoUrl != null && logo is String && logo.isNotEmpty) {
              return Organization(
                id: org.id,
                name: org.name,
                type: org.type,
                description: org.description,
                logoUrl: '$_baseUrl/api/files/organizations/${org.id}/$logo',
                website: org.website,
                contactEmail: org.contactEmail,
                contactPhone: org.contactPhone,
                contactName: org.contactName,
              );
            }
            return org;
          })
          .whereType<Organization>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Персональная сортировка: релевантность профилю.
  List<Post> _sortForYou(List<Post> posts, StudentProfile profile) {
    final scored = posts
        .where((p) => matchesAudience(p.audience, profile))
        .map((p) => (p, _scoreFor(p, profile)))
        .toList();
    scored.sort((a, b) {
      final score = b.$2.compareTo(a.$2);
      if (score != 0) return score;
      final date = (b.$1.publishedAt ?? DateTime(2000)).compareTo(
        a.$1.publishedAt ?? DateTime(2000),
      );
      return date != 0 ? date : a.$1.id.compareTo(b.$1.id);
    });
    return scored.map((e) => e.$1).toList();
  }

  /// Скоринг поста под профиль.
  int _scoreFor(Post p, StudentProfile profile) {
    var score = 0;
    if ((p.audience['groups'] as List? ?? []).contains(profile.group)) {
      score += 20;
    }
    if ((p.audience['departments'] as List? ?? []).contains(profile.department)) {
      score += 8;
    }
    if ((p.audience['levels'] as List? ?? []).contains(profile.level)) {
      score += 5;
    }
    if ((p.audience['courses'] as List? ?? [])
        .map((v) => '$v')
        .contains('${profile.course}')) {
      score += 5;
    }
    if (profile.institute != null && p.institutes.contains(profile.institute)) {
      score += 10;
    }
    if (profile.tags.isNotEmpty) {
      final overlap = p.tags.where(profile.tags.contains).length;
      score += overlap * 5;
    }
    if (p.institutes.isEmpty && p.campuses.isEmpty) {
      score += 3; // для всех
    }
    return score;
  }

  /// Приоритетные посты — вверх списка.
  List<Post> _priorityFirst(List<Post> posts) {
    final featured = posts.where((p) => p.isFeatured).toList();
    final normal = posts.where((p) => !p.isFeatured).toList();
    return [...featured, ...normal];
  }

  /// Слайды витрины главной.
  Future<List<SpotlightBanner>> fetchSpotlight() async {
    if (isOffline) return const [];

    final url =
        '$_baseUrl/api/collections/spotlight_banners/records'
        '?filter=is_active=true'
        '&sort=sort_order'
        '&perPage=20';

    final bytes = await AppHttpClient.instance.fetchBytes(url);
    if (bytes == null) return const [];

    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final items = json['items'] as List<dynamic>? ?? [];
      return items.map(_parseBanner).whereType<SpotlightBanner>().toList();
    } catch (_) {
      return const [];
    }
  }

  /// Теги интересов: настраиваются из веб-панели (коллекция interests).
  ///
  /// value тега = его заголовок: профиль хранит строки, и правка
  /// переименования в панели применится к новым заполнениям.
  Future<List<String>> fetchInterests() async {
    return (await fetchInterestOptions())
        .map((option) => option.title)
        .toList();
  }

  Future<List<InterestOption>> fetchInterestOptions() async {
    final rows = await _fetchCatalog('interests');
    return [
      for (final row in rows)
        if (row['title'] is String &&
            (row['title'] as String).trim().isNotEmpty)
          InterestOption(
            row['title'] as String,
            (row['category'] as String? ?? '').trim().isEmpty
                ? 'Общее'
                : row['category'] as String,
          ),
    ];
  }

  /// Опросы раздела «Опросы»: активные формы с kind = survey/anon_survey.
  ///
  /// Пустой kind = application (заявка из карточки поста) — сюда не
  /// попадает. Каждая метка «анонимный»/«не анонимный» — поле kind.
  Future<List<FormDefinition>> fetchSurveyForms() async {
    if (isOffline) return const [];

    final filter = Uri.encodeComponent(
      'is_active=true && (kind="survey" || kind="anon_survey")',
    );
    // sort нет: у forms нет системного created (ловушка 6.8 справки),
    // порядок задаёт панель своими полями — здесь порядок ответа.
    final url =
        '$_baseUrl/api/collections/surveys/records'
        '?filter=$filter'
        '&perPage=50';
    try {
      final items = <dynamic>[];
      var page = 1;
      var totalPages = 1;
      do {
        final bytes = await AppHttpClient.instance.fetchBytes(
          '$url&page=$page',
        );
        if (bytes == null) return const [];
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        totalPages = (json['totalPages'] as num?)?.toInt() ?? 1;
        items.addAll(json['items'] as List<dynamic>? ?? const []);
        page++;
      } while (page <= totalPages);
      // baseUrl — для обложек опросов (forms.image → полный URL).
      return items
          .map((e) => FormDefinition.tryParse(e, baseUrl: _baseUrl))
          .whereType<FormDefinition>()
          .where((f) => f.isSurveyKind)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Анкета по публичному номеру (forms.form_id, как post_id у постов).
  ///
  /// Так баннеры ссылаются на анкеты (link_form): тап открывает опросник
  /// сразу, минуя карточку поста. null = не найдена или сети нет.
  Future<FormDefinition?> fetchFormByPublicId(String publicId) async {
    if (isOffline) return null;

    final filter = Uri.encodeComponent('form_id="$publicId"');
    final url =
        '$_baseUrl/api/collections/surveys/records'
        '?filter=$filter'
        '&perPage=1';

    final bytes = await AppHttpClient.instance.fetchBytes(url);
    if (bytes == null) return null;

    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final items = json['items'] as List<dynamic>? ?? [];
      return items
          .map((e) => FormDefinition.tryParse(e, baseUrl: _baseUrl))
          .whereType<FormDefinition>()
          .firstOrNull;
    } catch (_) {
      return null;
    }
  }

  /// Институты из БД (коллекция institutes): панель управляет составом
  /// и порядком. Пусто/офлайн — пустой список, вызывающий берёт запас
  /// из Catalogs.
  ///
  /// Код нормализуется в нижний регистр: панель пишет «IIT», посты и
  /// профиль — «iit», а сравнение кодов в приложении строгое. Без
  /// нормализации чистка профиля (i.code == institute) стирала бы
  /// институт у всех живых пользователей.
  Future<List<InstituteRef>> fetchInstitutes() async {
    final rows = await _fetchCatalog('institutes');
    return [
      for (final r in rows)
        if (r['code'] is String && r['title'] is String)
          InstituteRef(
            code: (r['code'] as String).toLowerCase(),
            title: r['title'] as String,
            short: (r['short'] as String?) ?? r['code'] as String,
          ),
    ];
  }

  /// Уровни обучения из БД (коллекция levels). Код — в нижний регистр
  /// по той же причине, что и институты (см. fetchInstitutes).
  Future<List<LevelRef>> fetchLevels() async {
    final rows = await _fetchCatalog('levels');
    return [
      for (final r in rows)
        if (r['code'] is String && r['title'] is String)
          LevelRef(
            code: (r['code'] as String).toLowerCase(),
            title: r['title'] as String,
          ),
    ];
  }

  /// Общая выборка справочника: активные, по sort_order.
  Future<List<Map<String, dynamic>>> _fetchCatalog(String collection) async {
    if (isOffline) return const [];
    final url =
        '$_baseUrl/api/collections/$collection/records'
        '?filter=is_active=true'
        '&sort=sort_order'
        '&perPage=100';
    try {
      final rows = <Map<String, dynamic>>[];
      var page = 1;
      var totalPages = 1;
      do {
        final bytes = await AppHttpClient.instance.fetchBytes(
          '$url&page=$page',
        );
        if (bytes == null) return const [];
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        totalPages = (json['totalPages'] as num?)?.toInt() ?? 1;
        rows.addAll([
          for (final e in (json['items'] as List? ?? const []))
            if (e is Map) Map<String, dynamic>.from(e),
        ]);
        page++;
      } while (page <= totalPages);
      return rows;
    } catch (_) {
      return const [];
    }
  }

  /// Инкремент счётчика просмотров.
  ///
  /// Дедупликация на СЕРВЕРЕ (хук pb_hooks/metrics.pb.js): маршрут помнит
  /// пару (post_id, visitor) в служебной таблице и игнорирует повторные
  /// просмотры с того же устройства. [visitorId] — анонимный deviceId из
  /// LocalStore: персональных данных нет, это просто «кто уже видел».
  /// Прямой PATCH коллекции недоступен анониму — накрутить счётчик
  /// напрямую нельзя, только через маршрут с дедупликацией.
  ///
  /// false — сети нет/ошибка: Metrics положит вызов в офлайн-очередь.
  Future<bool> incrementViews(
    String postId, {
    required String visitorId,
  }) async {
    if (isOffline) return false;

    return AppHttpClient.instance.postJson(
      '$_baseUrl/api/metrics/view/$postId',
      const {},
      visitorId: visitorId,
    );
  }

  /// Изменение счётчика избранного: delta = 1 (добавили) | -1 (убрали).
  ///
  /// Тоже через маршрут хука: аноним не может править записи постов,
  /// а сервер дополнительно не даёт счётчику уйти ниже нуля (clamp).
  ///
  /// false — сети нет/ошибка: вызов повторится из офлайн-очереди.
  Future<bool> modifyFavorites(
    String postId,
    int delta, {
    required String visitorId,
  }) async {
    if (isOffline) return false;

    return AppHttpClient.instance.postJson('$_baseUrl/api/metrics/favorite', {
      'post_id': postId,
      'delta': delta,
    }, visitorId: visitorId);
  }

  /// Для заявок и регистраций сервер возвращает ключ доступа к статусу.
  Future<(FormSubmitResult, Map<String, dynamic>)> submitFormResponse({
    required String collection,
    required String formId,
    String? postId,
    required Map<String, dynamic> answers,
    required String deviceId,
  }) async {
    if (isOffline) {
      return (FormSubmitResult.networkError, const <String, dynamic>{});
    }
    var result = FormSubmitResult.networkError;
    Map<String, dynamic> reply = const {};
    await AppHttpClient.instance.postJson(
      '$_baseUrl/api/participation/$collection',
      {
        'form': formId,
        'post': ?postId,
        'answers': answers,
        'device_id': deviceId,
      },
      onResponse: (code, json) {
        if (code >= 200 && code < 300) {
          reply = json;
          result = json['registered'] == true
              ? FormSubmitResult.registered
              : FormSubmitResult.ok;
        } else if (code == 400) {
          final message = '${json['message']}'.toLowerCase();
          if (message.contains('уже отвечал')) {
            result = FormSubmitResult.duplicate;
          }
          if (message.contains('заверш')) result = FormSubmitResult.closed;
          if (message.contains('мест нет')) result = FormSubmitResult.full;
        }
      },
    );
    return (result, reply);
  }

  Future<FormSubmission?> updateParticipation(
    FormSubmission entry, {
    bool cancel = false,
  }) async {
    if (isOffline || !entry.canSync || (cancel && !entry.registered)) {
      return null;
    }
    final table = entry.registered ? 'registrations' : 'applications';
    final action = cancel ? 'cancel' : 'status';
    FormSubmission? updated;
    final ok = await AppHttpClient.instance.postJson(
      '$_baseUrl/api/participation/$table/$action',
      {'id': entry.entryId, 'receipt': entry.receipt},
      onResponse: (code, json) {
        if (code == 200 && json['state'] is String) {
          updated = FormSubmission.tryParse({
            ...entry.toJson(),
            'state': json['state'],
            'comment': json['comment'],
          });
        }
      },
    );
    return ok ? updated : null;
  }

  /// Сколько студентов уже заполнили анкету.
  ///
  /// Ответы закрыты для чтения (create-only), поэтому число приходит
  /// из отдельного маршрута хука (pb_hooks/forms.pb.js) и только число —
  /// без самих ответов. null = не удалось узнать (офлайн, ошибка).
  Future<int?> fetchFormResponsesCount(
    String formId, {
    String? postId,
    void Function(int)? onCapacity,
  }) async {
    if (isOffline) return null;

    final bytes = await AppHttpClient.instance.fetchBytes(
      '$_baseUrl/api/forms/responses-count/$formId${postId == null ? '' : '?post=$postId'}',
    );
    if (bytes == null) return null;
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (json['capacity'] is int) onCapacity?.call(json['capacity'] as int);
      final count = json['count'];
      return count is num ? count.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  /// Пост по публичному номеру (post_id вида 4Z65U4).
  ///
  /// Так баннеры ссылаются на посты (link_url = "post:XXXXXX"): студент
  /// видит номер, но внутренний record id не знает. Ищем по filter,
  /// раскрывая организацию и анкету — как в ленте.
  /// null = не найден или сети нет.
  Future<Post?> fetchPostByPublicId(String publicId) async {
    if (isOffline) return null;

    final filter = Uri.encodeComponent('post_id="$publicId"');
    final url =
        '$_baseUrl/api/collections/posts/records'
        '?filter=$filter'
        '&expand=organization,form'
        '&perPage=1';

    final bytes = await AppHttpClient.instance.fetchBytes(url);
    if (bytes == null) return null;
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final items = json['items'] as List<dynamic>? ?? [];
      return items.map(_parsePost).whereType<Post>().firstOrNull;
    } catch (_) {
      return null;
    }
  }

  // ---------- Парсинг ----------

  Post? _parsePost(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    if (id is! String || title is! String) return null;

    final expand = json['expand'] as Map<String, dynamic>?;
    final orgJson = expand?['organization'];
    final org = orgJson is Map ? Organization.tryParse(orgJson) : null;
    final formJson = expand?['form'];
    final form = formJson is Map ? FormDefinition.tryParse(formJson) : null;

    String? imageUrl;
    final imageField = json['image'];
    if (imageField is String && imageField.isNotEmpty) {
      imageUrl = '$_baseUrl/api/files/posts/$id/$imageField';
    }

    // Галерея: обложка первым слайдом + файлы gallery за ней.
    // Пустая галерея → список из одной обложки (или пустой, если и её нет).
    final galleryFiles = _strList(json['gallery']);
    final galleryUrls = [
      ?imageUrl,
      for (final f in galleryFiles) '$_baseUrl/api/files/posts/$id/$f',
    ];

    return Post(
      id: id,
      organizationId: json['organization'] as String? ?? org?.id ?? '',
      title: title,
      description: json['description'] as String? ?? '',
      type: json['type'] as String? ?? 'event',
      format: json['format'] as String? ?? 'offline',
      status: json['status'] as String? ?? 'published',
      publicId: _nonEmpty(json['post_id']),
      authorName: _nonEmpty(json['author_name']),
      gallery: galleryFiles,
      organizationName: org?.name,
      organizationType: org?.type,
      organizationLogoUrl: org?.logoUrl,
      organizationDescription: org?.description,
      organizationWebsite: org?.website,
      organizationContactEmail: org?.contactEmail,
      organizationContactPhone: org?.contactPhone,
      organizationContactName: org?.contactName,
      externalLink: json['external_link'] as String?,
      imageUrl: imageUrl,
      galleryUrls: json['gallery_urls'] is List
          ? _strList(json['gallery_urls'])
          : galleryUrls,
      startDate: _date(json['start_date']),
      endDate: _date(json['end_date']),
      publishedAt: _date(json['published_at']),
      campuses: _strList(json['campuses']),
      institutes: _strList(json['institutes']),
      directions: _strList(json['directions']),
      tags: _strList(json['tags']),
      isFeatured: json['is_featured'] as bool? ?? false,
      priorityWeight: (json['priority_weight'] as num?)?.toInt() ?? 0,
      audience: json['audience'] is Map
          ? Map<String, dynamic>.from(json['audience'] as Map)
          : const {},
      viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
      favoritesCount: (json['favorites_count'] as num?)?.toInt() ?? 0,
      formId: form?.id ?? (json['form'] as String?),
      formTitle: form?.title,
      formDefinition: form?.definition,
      formSuccessText: form?.successText,
      formKind: form?.kind,
      formPublicId: form?.formId,
      formInstantRegistration: form?.instantRegistration ?? false,
      formOncePerDevice: form?.oneResponsePerDevice ?? false,
      formAuthorName: form?.authorName,
      formEndDate: form?.endDate,
      formStatus: form?.status,
      formResultText: form?.resultText,
    );
  }

  SpotlightBanner? _parseBanner(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    if (id is! String || title is! String) return null;

    String? imageUrl;
    final imageField = json['image'];
    if (imageField is String && imageField.isNotEmpty) {
      imageUrl = '$_baseUrl/api/files/spotlight_banners/$id/$imageField';
    }

    return SpotlightBanner(
      id: id,
      title: title,
      subtitle: json['subtitle'] as String?,
      imageUrl: imageUrl,
      linkUrl: json['link_url'] as String?,
      // Панель пишет номера отдельными полями link_post / link_form
      // («PWUBVD» / «9AQ5UY»): без них баннер со ссылкой был
      // некликабельным.
      linkPost: json['link_post'] as String?,
      linkForm: json['link_form'] as String?,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  static List<String> _strList(Object? v) =>
      v is List ? v.whereType<String>().toList() : const [];

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  static String? _nonEmpty(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}

/// Конфигурация PocketBase.
class PocketBaseConfig {
  const PocketBaseConfig._();

  static final url = const String.fromEnvironment('POCKETBASE_URL').trim();

  static bool get isConfigured =>
      url.isNotEmpty && Uri.tryParse(url)?.hasScheme == true;
}
