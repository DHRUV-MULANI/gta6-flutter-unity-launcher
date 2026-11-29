import 'package:flutter/material.dart';

import '../ads/ad_banner.dart';
import '../ads/ad_consent_manager.dart';
import '../ads/ad_policy.dart';
import '../config/remote_app_config.dart';
import '../platform/app_platform.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _isDefaultHome;
  bool _privacyOptionsRequired = false;

  @override
  void initState() {
    super.initState();
    _loadHomeRole();
    RemoteAppConfig.instance.addListener(_onRemoteConfigChanged);
    AdConsentManager.instance.addListener(_onConsentChanged);
    _onConsentChanged();
  }

  @override
  void dispose() {
    RemoteAppConfig.instance.removeListener(_onRemoteConfigChanged);
    AdConsentManager.instance.removeListener(_onConsentChanged);
    super.dispose();
  }

  void _onRemoteConfigChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshApp() async {
    await RemoteAppConfig.instance.refresh(force: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('App configuration refresh finished.')),
    );
  }

  void _onConsentChanged() {
    if (mounted) {
      setState(
        () => _privacyOptionsRequired =
            AdConsentManager.instance.privacyOptionsRequired,
      );
    }
  }

  Future<void> _loadHomeRole() async {
    final value = await AppPlatform.isDefaultHome();
    if (mounted) setState(() => _isDefaultHome = value);
  }

  Future<void> _requestHomeRole() async {
    await AppPlatform.requestDefaultHome();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a Home app in the Android system dialog.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Application', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.home_outlined),
                    title: const Text('Default Home app'),
                    subtitle: Text(switch (_isDefaultHome) {
                      true => 'This app is the current Home app',
                      false => 'Optional launcher role is not enabled',
                      null => 'Checking Android role…',
                    }),
                    trailing: FilledButton.tonal(
                      onPressed: _requestHomeRole,
                      child: const Text('Choose'),
                    ),
                  ),
                  if (_privacyOptionsRequired) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Privacy options'),
                      subtitle: const Text(
                        'Review your advertising consent choices',
                      ),
                      onTap: AdConsentManager.instance.showPrivacyOptions,
                    ),
                  ],
                ],
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync),
                title: const Text('Refresh App'),
                trailing: RemoteAppConfig.instance.isFetching
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: RemoteAppConfig.instance.isFetching ? null : _refreshApp,
              ),
            ),
          ],
        ),
      ),
      const AdBanner(placement: AdPlacement.settingsBanner),
    ],
  );
}
