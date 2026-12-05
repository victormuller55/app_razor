import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/widgets/app_scaffold_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

class MenuPlaceholderPage extends StatelessWidget {
  const MenuPlaceholderPage({
    super.key,
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return scaffoldRazor(
      title: title,
      hideBackIcon: true,
      background: local.AppColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: local.AppColors.primary),
            appSizedBox(height: AppSpacing.normal),
            appText(
              title,
              bold: true,
              fontFamily: AppFonts.titulo,
              fontSize: AppFontSizes.medium,
              color: local.AppColors.text,
            ),
            appSizedBox(height: AppSpacing.small),
            appText(
              'Em breve',
              color: local.AppColors.textSecondary,
              fontSize: AppFontSizes.verySmall,
            ),
          ],
        ),
      ),
    );
  }
}
