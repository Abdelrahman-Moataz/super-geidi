import 'package:url_launcher/url_launcher.dart';

/// The brand site, not the game's own page. Every "Made by LookersHub" credit
/// opens this one address, on every platform.
const String brandUrl = 'https://lookershub.com';

Future<void> openBrand() async {
  final uri = Uri.parse(brandUrl);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // a phone with no browser still shows the credit; nothing to open
  }
}
