import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

enum PolicyDocumentType { privacy, terms }

/// Readable in-app draft Privacy Policy and Terms of Use pages used during
/// development until M7 hosts the public static pages.
class PolicyDocumentScreen extends StatelessWidget {
  const PolicyDocumentScreen({
    super.key,
    required this.type,
    this.policyVersion,
  });

  final PolicyDocumentType type;
  final String? policyVersion;

  static Future<void> open(
    BuildContext context, {
    required PolicyDocumentType type,
    String? policyVersion,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) =>
            PolicyDocumentScreen(type: type, policyVersion: policyVersion),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readingStyle = AppTheme.readingStyle(context);
    final isPrivacy = type == PolicyDocumentType.privacy;
    final title = isPrivacy ? 'Privacy Policy (Draft)' : 'Terms of Use (Draft)';
    final sections = isPrivacy ? _privacySections : _termsSections;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.primary, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      policyVersion != null
                          ? 'In-app development draft · Version $policyVersion'
                          : 'In-app development draft',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppTheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Public web pages will replace these in-app drafts before launch.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.onPrimaryContainer,
                      ),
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
                              color: AppTheme.primary,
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

  static const List<({String heading, String body})> _privacySections = [
    (
      heading: 'Who runs this app',
      body: "John: 25 Days is a free, noncommercial 25-day Gospel of John study operated by Carlo Bam for invited adults (18+) at St Luke's in Cape Town. Contact: carlobam7@gmail.com.",
    ),
    (
      heading: 'What we collect',
      body: 'When you sign in with Google, Firebase Authentication holds your Google account identifier, display name, and email address. In Firestore we store your accepted policy version and acceptance timestamp under your private user record, along with your group membership and up to 25 study completion dates. If you send in-app feedback, we save only your selected category, message, app version, and submission timestamp, with no name, email, or device identifiers. In a later update we plan to enable three basic usage events (sign-in, study completed, and reminder opened) with no personal details, invite codes, or study text. No ads or advertising IDs are used.',
    ),
    (
      heading: 'Why we use this information',
      body: 'We use this information only to sign you in, confirm that you agreed to the current policy version, save your study progress across devices, and show an aggregate daily completion count for your group. Other members never see your name, email, or individual attendance.',
    ),
    (
      heading: 'External Bible reading (ESV.org)',
      body: 'Tapping "Read on ESV.org" opens https://www.esv.org in your device browser. Your browser sends a normal web request to ESV.org under their own privacy policy. This app does not cache or store Bible text.',
    ),
    (
      heading: 'On-device preferences',
      body: 'Your text size and daily reminder preferences are stored locally on your device. Signing out clears account-scoped state and cancels scheduled local reminders.',
    ),
    (
      heading: 'Retention and account deletion',
      body: 'You can request deletion of your account and personal records at any time by emailing carlobam7@gmail.com (and via the in-app and web deletion flow once released). Requests are verified and completed within 30 days. After the 25-day study concludes, access expires and member data is purged.',
    ),
  ];

  static const List<({String heading, String body})> _termsSections = [
    (
      heading: 'Eligibility and purpose',
      body: "John: 25 Days is provided free of charge for invited adults aged 18 and older participating in the 25-day Gospel of John study at St Luke's, Cape Town. By using the app, you confirm that you are 18 or older.",
    ),
    (
      heading: 'Your account',
      body: 'Sign-in is through your own Google account. Please do not share private group invite codes outside your invited group. You may sign out or request account deletion at any time.',
    ),
    (
      heading: 'Content and external links',
      body: "Study questions by St Luke's, used with permission. Bible passage links open ESV.org in your external browser, which is governed by ESV.org's own terms.",
    ),
    (
      heading: 'Service availability and retirement',
      body: 'This study app is operated on a volunteer basis by Carlo Bam (carlobam7@gmail.com) for the duration of the 25-day study. Access will close after the study period ends.',
    ),
    (
      heading: 'Updates to these terms',
      body: 'If our Privacy Policy or Terms change, the app will ask you to review and agree to the new version before continuing.',
    ),
  ];
}
