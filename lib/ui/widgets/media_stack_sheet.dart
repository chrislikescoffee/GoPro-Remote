import 'package:flutter/material.dart';
import '../../controllers/hero5_controller.dart';
import '../../models/media_item.dart';
import '../../theme/app_theme.dart';
import 'media_thumbnail.dart';
import 'media_viewer_screen.dart';

/// Shared delete confirmation dialog (manual delete only, explicit confirmation).
Future<bool> showDeleteConfirmDialog(BuildContext context, int fileCount) async {
  final c = context.colors;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.borderStrong),
      ),
      title: Text(
        'Delete from GoPro SD Card?',
        style: TextStyle(fontWeight: FontWeight.w800, color: c.text),
      ),
      content: Text(
        'This permanently removes $fileCount file${fileCount > 1 ? 's' : ''} from your HERO5 Black\'s SD card. Copies already saved to your phone Gallery won\'t be touched.',
        style: TextStyle(color: c.text2),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancel', style: TextStyle(color: c.text2)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: FilledButton.styleFrom(backgroundColor: c.red),
          child: const Text('Delete Permanently'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Stack browser sheet for grouped Bursts, Time Lapse sequences, and Multi-Chapter videos.
Future<void> showMediaStackSheet({
  required BuildContext context,
  required Hero5Controller controller,
  required MediaGroup group,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => ListenableBuilder(
      listenable: controller,
      builder: (ctx, _) {
        final c = ctx.colors;
        final subtitle = switch (group.stackType) {
          MediaStackType.chapters => 'Multi-chapter long video',
          MediaStackType.burst => 'Grouped burst photo sequence',
          MediaStackType.timeLapse => 'Grouped time lapse sequence',
          MediaStackType.none => '',
        };

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, scrollController) => SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.surface3,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${group.coverFile.filename} · ${group.countBadge ?? ''}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: c.text,
                              ),
                            ),
                            Text(
                              '$subtitle · ${group.formattedSize} total',
                              style: TextStyle(fontSize: 12, color: c.text2),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(Icons.close, color: c.text2),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    itemCount: group.files.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final file = group.files[index];
                      final saved = controller.isFileSaved(file);
                      return Material(
                        color: c.surface2,
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () {
                            Navigator.of(ctx).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MediaViewerScreen(
                                  controller: controller,
                                  file: file,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 64,
                                    height: 44,
                                    child: MediaThumbnail(file: file),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.demoLabel ??
                                            (group.stackType == MediaStackType.chapters
                                                ? 'Chapter ${index + 1}'
                                                : 'Frame #${index + 1}'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: c.text,
                                        ),
                                      ),
                                      Text(
                                        '${file.filename} · ${file.formattedSize}',
                                        style: TextStyle(fontSize: 11, color: c.text2),
                                      ),
                                    ],
                                  ),
                                ),
                                if (saved)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.green.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(color: c.green.withValues(alpha: 0.45)),
                                    ),
                                    child: Text(
                                      '✓ Saved',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: c.green,
                                      ),
                                    ),
                                  )
                                else
                                  FilledButton.tonalIcon(
                                    onPressed: () => controller.enqueueFilesForDownload([file]),
                                    icon: const Icon(Icons.download_rounded, size: 16),
                                    label: const Text('Save'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: c.cyanDim,
                                      foregroundColor: c.cyan,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            controller.enqueueFilesForDownload(group.files);
                            Navigator.of(ctx).pop();
                          },
                          icon: const Icon(Icons.download_rounded),
                          label: Text('Save Entire Group (${group.countBadge ?? group.files.length})'),
                          style: FilledButton.styleFrom(
                            backgroundColor: c.cyan,
                            foregroundColor: const Color(0xFF04131C),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        onPressed: () async {
                          final ok = await showDeleteConfirmDialog(ctx, group.files.length);
                          if (ok && ctx.mounted) {
                            await controller.deleteFiles(group.files);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          }
                        },
                        icon: Icon(Icons.delete_outline_rounded, color: c.red),
                        style: IconButton.styleFrom(
                          backgroundColor: c.red.withValues(alpha: 0.15),
                          padding: const EdgeInsets.all(14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
