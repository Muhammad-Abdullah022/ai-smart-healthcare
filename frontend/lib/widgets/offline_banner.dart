import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_client.dart';

/// "No internet — showing saved data" strip. Shows only while the server cannot be reached.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ApiClient.offline,
      builder: (context, offline, _) => !offline
          ? const SizedBox.shrink()
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.warningTint, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.cloud_off_rounded, color: AppColors.warning, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    Localizations.localeOf(context).languageCode == 'ur'
                        ? 'انٹرنیٹ نہیں — محفوظ شدہ معلومات دکھائی جا رہی ہیں۔ دوا کے الارم پھر بھی بجیں گے۔'
                        : 'No internet — showing saved data. Medicine alarms still ring.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.text),
                  ),
                ),
              ]),
            ),
    );
  }
}
