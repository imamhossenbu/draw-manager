import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import 'common.dart';

/// The router's error page: an unknown link lands here instead of the stock error screen.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(
                    child: SoftCard(
                      width: 96,
                      radius: 28,
                      padding: EdgeInsets.all(25),
                      child: Icon(Icons.explore_off_rounded, size: 46, color: context.palette.primary),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('notFound.title'.tr(),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text('notFound.body'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: context.palette.muted, height: 1.6)),
                  const SizedBox(height: 24),
                  AppButton(label: 'notFound.home'.tr(), onPressed: () async => context.go('/home')),
                ]),
              ),
            ),
          ),
        ),
      );
}
