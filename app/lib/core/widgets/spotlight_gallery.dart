import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_http_client.dart';
import '../../data/crash_reporting.dart';
import '../../data/models.dart';
import '../theme/app_theme.dart';
import '../../state/providers.dart';

/// Индекс слайда для физически бесконечного `PageView`.
///
/// Возвращает остаток от деления, поэтому после последнего слайда идёт
/// первый, а не дотягивание за край с возвратом. Стартовая страница кратна
/// всем допустимым размерам витрины (2–5 слайдов).
int spotlightIndex(int page, int count) {
  assert(count > 0, 'в витрине должен быть хотя бы один слайд');
  return page % count;
}

/// Витрина главной: баннеры, которые листаются сами.
///
/// Это **отдельная сущность**, а не выборка постов: слайды создаёт
/// администратор в консоли (`spotlight_banners`), поэтому баннер не попадает
/// в ленту и не требует помечать обычную карточку «приоритетной».
///
/// Баннер может ссылаться на пост по публичному номеру: link_url =
/// "post:4Z65U4". Такие тапы не уходят в браузер — [onOpenPost] получает
/// номер, и хост-экран открывает детали поста (запрос по post_id).
///
/// Если слайдов нет, витрина не строится — пустой блок выше ленты только
/// отнимал бы экран.
class SpotlightGallery extends ConsumerStatefulWidget {
  const SpotlightGallery({
    super.key,
    required this.banners,
    this.onOpenPost,
    this.onOpenForm,
    this.active = true,
  });

  final List<SpotlightBanner> banners;
  final bool active;
  final void Function(String publicId)? onOpenPost;
  final void Function(String formId)? onOpenForm;

  @override
  ConsumerState<SpotlightGallery> createState() => _SpotlightGalleryState();
}

class _SpotlightGalleryState extends ConsumerState<SpotlightGallery>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _startPage = 60000;
  late final _controller = PageController(
    viewportFraction: .9,
    initialPage: _startPage,
  );
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  int _physicalPage = _startPage;
  Timer? _next;
  bool _touching = false;
  bool _foreground = true;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progress.addStatusListener((status) {
      if (status != AnimationStatus.completed || !_enabled) return;
      _next = Timer(const Duration(milliseconds: 150), () {
        if (!mounted ||
            !_enabled ||
            !widget.active ||
            _touching ||
            !_controller.hasClients) {
          return;
        }
        _controller.nextPage(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      });
    });
  }

  void _sync() {
    _next?.cancel();
    if (_enabled &&
        widget.active &&
        !_touching &&
        _foreground &&
        widget.banners.length > 1) {
      if (_progress.isCompleted) _progress.reset();
      _progress.forward();
    } else {
      _progress.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didUpdateWidget(SpotlightGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) _progress.reset();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _next?.cancel();
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.banners.isEmpty) return const SizedBox.shrink();
    return Listener(
      onPointerDown: (_) {
        _touching = true;
        _sync();
      },
      onPointerUp: (_) {
        _touching = false;
        _sync();
      },
      onPointerCancel: (_) {
        _touching = false;
        _sync();
      },
      child: SizedBox(
        height: 164,
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is ScrollEndNotification) _sync();
            return false;
          },
          child: PageView.builder(
            controller: _controller,
            onPageChanged: (i) {
              setState(() => _physicalPage = i);
              _progress.reset();
              _sync();
            },
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: _Card(
                banner:
                    widget.banners[spotlightIndex(i, widget.banners.length)],
                onOpenPost: widget.onOpenPost,
                onOpenForm: widget.onOpenForm,
                progress: i == _physicalPage
                    ? _progress
                    : const AlwaysStoppedAnimation<double>(0),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Карточка витрины: обложка, заголовок, подпись. Тап ведёт по ссылке, если
/// администратор её задал. Приоритет (контракт 6.3): пост (link_post) →
/// анкета (link_form) → внешний URL → ничего.
class _Card extends StatelessWidget {
  const _Card({
    required this.banner,
    required this.progress,
    this.onOpenPost,
    this.onOpenForm,
  });

  final Animation<double> progress;

  final SpotlightBanner banner;
  final void Function(String publicId)? onOpenPost;
  final void Function(String formId)? onOpenForm;

  Future<void> _open() async {
    // Пост-ссылка (в любом формате): экран поста, не браузер.
    final postRef = banner.linkPostId;
    if (postRef != null) {
      onOpenPost?.call(postRef);
      return;
    }
    // Анкета-ссылка: опросник сразу, без карточки поста.
    final formRef = banner.linkFormId;
    if (formRef != null) {
      onOpenForm?.call(formRef);
      return;
    }

    final link = banner.linkUrl;
    if (link == null || link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final hasLink = banner.hasLink;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: AppShadows.card(brightness),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: InkWell(
            onTap: hasLink ? _open : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Cover(banner: banner),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xCC000000)],
                      stops: [0.35, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: hasLink ? 54 : 14,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        banner.title,
                        style: AppText.cardTitle.copyWith(color: Colors.white),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((banner.subtitle ?? '').isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          banner.subtitle!,
                          style: AppText.caption.copyWith(
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedBuilder(
                    animation: progress,
                    builder: (_, _) => LinearProgressIndicator(
                      value: progress.value,
                      minHeight: 3,
                      backgroundColor: Colors.white.withValues(alpha: .25),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Colors.white,
                      ),
                    ),
                  ),
                ),
                if (banner.linkFormId != null)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: _FormStatusBadge(formId: banner.linkFormId!),
                  ),
                if (hasLink)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: _OpenBadge(
                      kind: banner.linkPostId != null
                          ? _BadgeKind.post
                          : banner.linkFormId != null
                          ? _BadgeKind.form
                          : _BadgeKind.url,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _BadgeKind { post, form, url }

class _OpenBadge extends StatelessWidget {
  const _OpenBadge({required this.kind});
  final _BadgeKind kind;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.35),
      shape: BoxShape.circle,
    ),
    child: Icon(
      switch (kind) {
        _BadgeKind.post => Icons.article_rounded,
        _BadgeKind.form => Icons.ballot_rounded,
        _BadgeKind.url => Icons.open_in_new_rounded,
      },
      size: 14,
      color: Colors.white,
    ),
  );
}

/// Обложка баннера. Правила те же, что у постов (см. post_image.dart):
/// фото → ровная заглушка, без иконок поверх недогруженного кадра.
class _Cover extends StatelessWidget {
  const _Cover({required this.banner});
  final SpotlightBanner banner;

  @override
  Widget build(BuildContext context) {
    final place = ColoredBox(
      color: AppColors.placeholder(Theme.of(context).brightness),
      child: Center(
        child: Icon(
          Icons.campaign_rounded,
          size: 30,
          color: AppColors.secondaryLight,
        ),
      ),
    );

    final url = banner.imageUrl;
    if (url == null || url.isEmpty) return place;

    return AppNetworkImage(
      url: url,
      fit: BoxFit.cover,
      placeholder: place,
      errorWidget: Builder(
        builder: (_) {
          CrashReporting.report(
            Exception('Spotlight cover: failed to load $url'),
            StackTrace.current,
            context: 'spotlight_cover_load:$url',
          );
          return place;
        },
      ),
    );
  }
}

class _FormStatusBadge extends ConsumerWidget {
  const _FormStatusBadge({required this.formId});
  final String formId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submitted =
        ref.watch(hasSubmittedFormProvider(formId)) ||
        ref.watch(formSubmissionsProvider).any((s) => s.formId == formId);
    final opened = ref.watch(localStoreProvider).hasOpenedForm(formId);
    if (!submitted && !opened) return const SizedBox.shrink();
    final sent = submitted;
    final color = sent ? AppColors.success : AppColors.danger;
    final text = sent ? 'отправлено' : 'не отправлено';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
