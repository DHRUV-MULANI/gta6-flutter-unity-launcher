import 'package:flutter/material.dart';

import '../ads/ad_policy.dart';
import '../ads/native_ad_card.dart';
import '../platform/app_platform.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<List<DownloadRecord>>(
    future: AppPlatform.getDownloads(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(child: Text('Library unavailable: ${snapshot.error}'));
      }
      final items = snapshot.data!
          .where((item) => item.state == 'complete')
          .toList();
      if (items.isEmpty) {
        return ListView(
          padding: EdgeInsets.all(14),
          children: [
            SizedBox(height: 80),
            Center(child: Text('Completed video downloads will appear here.')),
            SizedBox(height: 20),
            NativeAdCard(placement: AdPlacement.libraryNative),
          ],
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: items.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == items.length) {
            return const NativeAdCard(placement: AdPlacement.libraryNative);
          }
          final item = items[index];
          return Card(
            child: ListTile(
              leading: const Icon(Icons.video_file_outlined),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: const Text('Saved in Downloads/Video_downloader'),
              trailing: IconButton(
                tooltip: 'Open video',
                icon: const Icon(Icons.play_circle_outline),
                onPressed: () async {
                  final opened = await AppPlatform.openDownload(item.id);
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No app can play this file.'),
                      ),
                    );
                  }
                },
              ),
            ),
          );
        },
      );
    },
  );
}
