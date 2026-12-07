import 'package:material_ui/material_ui.dart';

import '../services/legal_links.dart';
import '../theme/app_theme.dart';

export '../services/legal_links.dart'
    show LegalLinkLauncher, PolicyDocumentType, publicSupportEmail;

/// Offline in-app copy of the hosted Privacy Policy, Terms of Use, and Delete
/// Account pages (`https://bible-study-john.web.app/privacy`, `/terms`,
/// `/delete-account`).
///
/// Calling [PolicyDocumentScreen.open] attempts to open the hosted page in the
/// external browser first, and automatically opens this in-app copy when the
/// device is offline or the external browser cannot be launched.
class PolicyDocumentScreen extends StatelessWidget {
  const PolicyDocumentScreen({
    super.key,
    required this.type,
    this.policyVersion,
    this.launcher = const LegalLinkLauncher(),
  });

  final PolicyDocumentType type;
  final String? policyVersion;
  final LegalLinkLauncher launcher;

  /// Opens the hosted URL on Firebase Hosting when online; falls back to the
  /// matching in-app offline copy if offline or if launching fails.
  static Future<void> open(
    BuildContext context, {
    required PolicyDocumentType type,
    String? policyVersion,
    LegalLinkLauncher? launcher,
  }) async {
    final effectiveLauncher = launcher ?? const LegalLinkLauncher();
    final openedHosted = await effectiveLauncher.tryOpenHosted(type);
    if (openedHosted || !context.mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => PolicyDocumentScreen(
          type: type,
          policyVersion: policyVersion,
          launcher: effectiveLauncher,
        ),
      ),
    );
  }

  Future<void> _retryOpenHosted(BuildContext context) async {
    final opened = await launcher.tryOpenHosted(type);
    if (!context.mounted || opened) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the web page right now. Showing the offline in-app copy.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final hostedUrl = launcher.uriFor(type).toString();
    final title = switch (type) {
      PolicyDocumentType.privacy => 'Privacy Policy',
      PolicyDocumentType.terms => 'Terms of Use',
      PolicyDocumentType.deleteAccount => 'Delete Account & Data',
    };
    final sections = switch (type) {
      PolicyDocumentType.privacy => _privacySections,
      PolicyDocumentType.terms => _termsSections,
      PolicyDocumentType.deleteAccount => _deleteAccountSections,
    };

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const Key('policy_offline_banner'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.primary, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      policyVersion != null
                          ? 'Offline in-app copy · Version $policyVersion'
                          : 'Offline in-app copy',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Official web page: $hostedUrl',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('policy_open_web_button'),
                      onPressed: () => _retryOpenHosted(context),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Open on web'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < sections.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            sections[i].heading,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: palette.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(sections[i].body, style: readingStyle),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const String privacyLastUpdated = '2 December 2026';
  static const String termsLastUpdated = '2 December 2026';

  static const List<({String heading, String body})> _privacySections = [
    (
      heading: 'Who runs this app',
      body:
          'Bible Study: John is a free, noncommercial 25-day Gospel of John study operated on a volunteer basis for invited adults aged 18 and older in your church group. Contact the app administrator at $publicSupportEmail. Last updated: $privacyLastUpdated.',
    ),
    (
      heading: 'What the app stores',
      body: 'Google account (via Firebase Authentication): your Google user ID, display name, and email address so you can sign in (kept in Firebase Auth and not copied into the study database). In Firestore: your accepted policy version and acceptance date, your group membership and invite code, up to 25 server-recorded study completion times (no written answers), and your group daily total (integer count only, with no names, emails, user IDs, or attendance lists). If you choose to send in-app feedback, we save only the feedback type, your message (up to 1,000 characters), the app version, and the server submission time, with no name, email, user ID, or device identifiers. Local data on your device: your text size, colour theme (including warm cream background), night mode, daily reminder enabled state and time, and a small reading tip counter stay on your phone only. If you mark a study done while offline, the study number and completion time are saved on your phone (keyed to your account) until they sync, and are then removed (or cleared immediately if you delete your account).',
    ),
    (
      heading: 'No ads and no Analytics in this version',
      body: 'Analytics is not used in this version of the app. There are no advertisements, advertising IDs, in-app payments, social wall, messages, or member directory.',
    ),
    (
      heading: 'How your data is used',
      body: 'We use your data only to sign you in, confirm you agreed to the current policy version, unlock one study per Cape Town calendar day, save your progress and streak across devices, display your group daily total count, and read optional anonymous feedback. Peer devices see only today\'s count number (though in a very small group a count change may still allow inference).',
    ),
    (
      heading: 'Where your data is stored',
      body: 'Cloud Firestore data is stored in Google Cloud\'s Johannesburg region (africa-south1). Firebase Authentication is a Google service that may process sign-in data outside South Africa.',
    ),
    (
      heading: 'External Bible reading (ESV.org)',
      body: 'Tapping "Read on ESV.org" opens https://www.esv.org in an in-app reading window (falling back to your device\'s web browser if needed). Your device sends a normal web request directly to ESV.org, governed by ESV.org\'s own privacy policy and terms. This app does not use the ESV API, does not cache Bible text, and does not send your account details to ESV.org.',
    ),
    (
      heading: 'Deleting your account and study closure',
      body:
          'You can delete your account immediately inside the app in Settings ("Delete my account and data", or on the updated-policy screen). This deletes your Firestore consent record, group membership and study progress, and Firebase Authentication sign-in right away, cancels local reminders, clears queued offline completions on that phone, and signs you out. You can rejoin later with an invite code. If you have already uninstalled the app or cannot sign in, email $publicSupportEmail from the Google email address you used (see https://bible-study-john.web.app/delete-account); the app administrator verifies ownership and removes your records within 30 days. Offline devices cannot be remotely wiped until they reconnect, and Google service logs follow Google\'s retention schedules. When the 25-day study closes, access expires and member data is removed.',
    ),
    (
      heading: 'Your rights',
      body:
          'Under South Africa\'s Protection of Personal Information Act (POPIA), you may ask to access, correct, or delete your personal information by emailing $publicSupportEmail, and you may lodge a complaint with the Information Regulator (inforegulator.org.za).',
    ),
  ];

  static const List<({String heading, String body})> _termsSections = [
    (
      heading: 'Eligibility and purpose (Adults 18+ only)',
      body:
          'Bible Study: John is provided free of charge for invited adults aged 18 and older participating in the 25-day Gospel of John study with your church group. By using the app, you confirm that you are 18 or older. Last updated: $termsLastUpdated.',
    ),
    (
      heading: 'Your account and invite code',
      body: 'Sign-in is through your own Google account via Firebase Authentication. Group access requires an invite code provided for your group. You may sign out or delete your account and data at any time.',
    ),
    (
      heading: 'Acceptable use',
      body: 'Please keep your private group invite code to yourself and do not share it outside your invited group. Do not misuse or disrupt the app, try to bypass study unlock rules or access another member\'s data, or copy or reverse engineer the app.',
    ),
    (
      heading: 'Content credit and external links',
      body: "Study questions provided for your church group, used with permission. Bible passage links open https://www.esv.org in an in-app reading window (or your device's web browser if needed), governed by ESV.org's own terms and privacy policy.",
    ),
    (
      heading: 'No ads and no Analytics in this version',
      body: 'This app is free and noncommercial, with no ads, no payments, and no Analytics in this version.',
    ),
    (
      heading: 'Service availability and retirement',
      body:
          'This study app is operated on a volunteer basis by the app administrator ($publicSupportEmail) for the duration of the 25-day study. When the study closes, access expires and member data is removed. If our Privacy Policy or Terms change, the app will ask you to review and agree to the new version before continuing.',
    ),
    (
      heading: 'Limitation of liability',
      body: 'Bible Study: John is provided free of charge and "as is", without warranties of any kind. To the extent permitted by South African law, the app administrator is not liable for any losses or damages arising from your use of, or inability to use, the app.',
    ),
    (
      heading: 'Governing law',
      body: 'These Terms of Use are governed by the laws of the Republic of South Africa.',
    ),
  ];

  static const List<({String heading, String body})> _deleteAccountSections = [
    (
      heading: 'Delete inside the app (immediate)',
      body: 'Open Settings and tap "Delete my account and data" (also available on the updated-policy consent screen). After you confirm, the app immediately deletes your consent record, group membership and study progress, and Firebase Authentication sign-in, cancels local reminders, clears queued offline completions on that phone, and signs you out. You can rejoin later with an invite code.',
    ),
    (
      heading: 'Delete by email (no sign-in needed)',
      body:
          'If you uninstalled the app or cannot sign in, email $publicSupportEmail from the Google email address you used in the app with the subject "Delete my Bible Study: John account". You can also view instructions at https://bible-study-john.web.app/delete-account.',
    ),
    (
      heading: 'What is removed and timing',
      body: 'In-app deletion happens right away. For email requests, the app administrator verifies ownership and permanently deletes your Firebase Authentication account, consent record, and group membership/progress record within 30 days. Aggregate group daily counts (integer only) and anonymous feedback messages are not linked to your identity, and Analytics is not used in this version. Offline devices cannot be remotely wiped until they reconnect (uninstalling removes local data immediately), and Google service logs follow Google\'s retention schedules.',
    ),
  ];
}
