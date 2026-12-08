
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
  });

  final List<SpotlightBanner> banners;
  final void Function(String publicId)? onOpenPost;
  final void Function(String formId)? onOpenForm;

  @override
  ConsumerState<SpotlightGallery> createState() => _SpotlightGalleryState();
}

class _SpotlightGalleryState extends ConsumerState<SpotlightGallery> {
  static const _height = 150.0;

  // Физически бесконечный ряд начинается кратно 2, 3, 4 и 5: первый кадр
  // всегда логический ноль, а границ у PageView просто нет.
  static const _startPage = 60000;

  late final PageController _controller = PageController(
    viewportFraction: 0.86,
    initialPage: _startPage,
  );
  late int _page = spotlightIndex(_startPage, widget.banners.length);

  /// Автолистание включается от двух слайдов: один и так виден целиком.
  /// Заодно это не мешает тестам — без таймера анимации нет и
  /// `pumpAndSettle` не зависает.
  bool get _autoScroll => widget.banners.length > 1;

  @override
  void initState() {
    super.initState();

  }

  @override
  void didUpdateWidget(SpotlightGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.banners.length != oldWidget.banners.length &&
        widget.banners.isNotEmpty) {
      // Физическая позиция контроллера остаётся, нормализуем только точку.
      _page = spotlightIndex(_page, widget.banners.length);
    }

  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.banners.length;
    return Column(
      children: [
        SizedBox(
          height: _height,
          child: PageView.builder(
            controller: _controller,
            // Активная карточка всегда по центру, по бокам — одинаковые
            // половинки соседних. При `padEnds: false` первая прижималась к
            // краю: слева щели нет, справа большая, и лента перестаёт
            // выглядеть бесконечной. Это верно и для двух слайдов: ряд
            // виртуально бесконечный, поэтому сосед есть с обеих сторон.
            padEnds: true,
            // itemCount нет намеренно: физический ряд бесконечный, поэтому
            // таймер не может упереться в последнюю страницу и отпружинить.
            onPageChanged: (i) =>
                setState(() => _page = spotlightIndex(i, count)),
            itemBuilder: (_, i) => Padding(
              // Одинаковые боковые поля у всех карточек: размер не зависит
              // от позиции, поэтому активная не «дышит».
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: _Card(
                banner: widget.banners[spotlightIndex(i, count)],
                onOpenPost: widget.onOpenPost,
                onOpenForm: widget.onOpenForm,
              ),
            ),
          ),
        ),
        if (_autoScroll) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < count; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? Theme.of(context).colorScheme.primary
                        : AppColors.separator(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Карточка витрины: обложка, заголовок, подпись. Тап ведёт по ссылке, если
/// администратор её задал. Приоритет (контракт 6.3): пост (link_post) →
/// анкета (link_form) → внешний URL → ничего.
class _Card extends StatelessWidget {
  const _Card({required this.banner, this.onOpenPost, this.onOpenForm});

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
                  right: 14,
                  bottom: 12,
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
      errorWidget: Builder(builder: (_) {
        CrashReporting.report(
          Exception('Spotlight cover: failed to load $url'),
          StackTrace.current,
          context: 'spotlight_cover_load:$url',
        );
        return place;
      }),
    );
  }
}


class _FormStatusBadge extends ConsumerWidget {
  const _FormStatusBadge({required this.formId});
  final String formId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final submitted = ref.watch(hasSubmittedFormProvider(formId)) ||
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
        style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
