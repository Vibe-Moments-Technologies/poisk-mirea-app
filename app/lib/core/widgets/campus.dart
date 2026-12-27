import 'package:flutter/material.dart';

import '../../data/models.dart';

Widget campusArt(
  String name, {
  double? size,
  BoxFit fit = BoxFit.contain,
  Color? color,
}) => Image.asset(
  'assets/campus/$name.png',
  width: size,
  height: size,
  fit: fit,
  color: color,
  excludeFromSemantics: true,
);

Widget campusIcon(String name, Color color, {double size = 23}) =>
    campusArt('ic_$name', size: size, color: color);

String artFor(Post p) {
  final text = '${p.title} ${p.tags.join(" ")}'.toLowerCase();
  if (RegExp('спорт|кубок|турнир|баскет').hasMatch(text)) return 'ball';
  if (RegExp('музык|концерт|фестив').hasMatch(text)) return 'cat';
  if (RegExp('волонт').hasMatch(text)) return 'love';
  if (RegExp('наук|лаборатор').hasMatch(text)) return 'orbit';
  if (RegExp('хакатон|программ|разработ').hasMatch(text) || p.isCareer) {
    return 'computer';
  }
  return 'campus';
}

class CampusHeading extends StatelessWidget {
  const CampusHeading(
    this.title, {
    super.key,
    this.action,
    this.onTap,
    this.icon = Icons.arrow_forward_rounded,
  });
  final String title;
  final String? action;
  final VoidCallback? onTap;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -.75,
          ),
        ),
      ),
      if (action != null)
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 4)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                action!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 16),
            ],
          ),
        ),
    ],
  );
}
