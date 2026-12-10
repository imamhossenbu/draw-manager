import 'package:flutter/material.dart';

import '../core/motion.dart';
import '../core/palette.dart';

/// A person's round picture: the photo at [url] fading in over the initial letter of [name] on
/// a primary circle. The letter stays when there is no photo, while it loads, and when it fails.
/// [image] (a local preview, e.g. a just-picked photo) wins over [url].
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.url, required this.name, this.size = 44, this.image});

  final String? url;
  final String name;
  final double size;
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initial = name.trim().isEmpty ? '' : name.trim().characters.first;
    final letter = Container(
      key: const ValueKey('avatar-initial'),
      alignment: Alignment.center,
      color: p.primary,
      child: Text(initial,
          style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w700, fontSize: size * 0.41, height: 1.2)),
    );
    final provider = image ?? (url == null || url!.isEmpty ? null : NetworkImage(url!));
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: provider == null
            ? letter
            : Stack(fit: StackFit.expand, children: [
                letter,
                Image(
                  key: const ValueKey('avatar-photo'),
                  image: provider,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  frameBuilder: (context, child, frame, sync) => sync
                      ? child
                      : AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: Motion.of(context).normal,
                          curve: MotionTokens.enter,
                          child: child,
                        ),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ]),
      ),
    );
  }
}
