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
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(Icons.explore_off_rounded, size: 46, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('notFound.title'.tr(),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text('notFound.body'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: AppColors.muted, height: 1.6)),
                  const SizedBox(height: 24),
                  AppButton(label: 'notFound.home'.tr(), onPressed: () async => context.go('/home')),
                ]),
              ),
            ),
          ),
        ),
      );
}
