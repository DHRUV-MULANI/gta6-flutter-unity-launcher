import 'package:flutter/material.dart';

import '../ads/ad_policy.dart';
import '../ads/aggressive_ad_controller.dart';
import '../ads/native_ad_card.dart';
import '../platform/app_platform.dart';
import '../widgets/installed_app_icon.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key});

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  final _searchController = TextEditingController();
  late Future<List<InstalledApp>> _apps;
  String _query = '';

  @override
  void initState() {
    super.initState();
    AggressiveAdController.instance.initialize();
    _apps = AppPlatform.getLaunchableApps();
    _searchController.addListener(
      () => setState(() => _query = _searchController.text),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() => setState(
    () => _apps = AppPlatform.getLaunchableApps(forceRefresh: true),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search apps',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Refresh apps',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
          ),
        ),
      ),
      Expanded(
        child: FutureBuilder<List<InstalledApp>>(
          future: _apps,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text('Apps could not be loaded: ${snapshot.error}'),
              );
            }
            final apps = snapshot.data!
                .where(
                  (app) =>
                      app.label.toLowerCase().contains(_query.toLowerCase()),
                )
                .toList(growable: false);
            if (apps.isEmpty) {
              return const Center(child: Text('No matching apps.'));
            }
            const firstPageCount = 16;
            final firstCount = apps.length.clamp(0, firstPageCount);
            Widget appTile(int index) {
              final app = apps[index];
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onLongPress: () => _showAppActions(app),
                onTap: () async {
                  try {
                    await AggressiveAdController.instance.launchApp(
                      app.packageName,
                    );
                  } on Exception catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Could not launch ${app.label}: $error',
                          ),
                        ),
                      );
                    }
                  }
                },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    InstalledAppIcon(app: app, size: 52),
                    const SizedBox(height: 7),
                    Text(
                      app.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              );
            }

            Widget appGrid(int start, int count) => SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: .82,
                ),
                delegate: SliverChildBuilderDelegate(
                  (_, index) => appTile(start + index),
                  childCount: count,
                ),
              ),
            );
            return CustomScrollView(
              slivers: [
                appGrid(0, firstCount),
                if (apps.length > 8)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: NativeAdCard(placement: AdPlacement.appsNative),
                    ),
                  ),
                if (apps.length > firstCount)
                  appGrid(firstCount, apps.length - firstCount),
              ],
            );
          },
        ),
      ),
    ],
  );

  Future<void> _showAppActions(InstalledApp app) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: InstalledAppIcon(app: app, size: 42),
            title: Text(app.label),
            subtitle: Text(app.packageName),
          ),
          ListTile(
            leading: const Icon(Icons.settings_applications_outlined),
            title: Text(
              app.packageName == AppPlatform.ownPackageName
                  ? 'App info'
                  : 'App info and uninstall',
            ),
            subtitle: const Text('Opens Android app settings'),
            onTap: () {
              Navigator.pop(context);
              AppPlatform.openPackageSettings(app.packageName);
            },
          ),
        ],
      ),
    ),
  );
}
