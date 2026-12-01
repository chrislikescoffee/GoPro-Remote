import 'package:flutter/material.dart';
import '../controllers/hero5_controller.dart';
import '../models/media_item.dart';
import '../theme/app_theme.dart';
import 'widgets/diagnostics_sheet.dart';
import 'widgets/media_stack_sheet.dart';
import 'widgets/media_thumbnail.dart';
import 'widgets/media_viewer_screen.dart';

/// Variant B Media Gallery:
/// - Sticky All / Video / Photo filter bar + Multi-Select toggle
/// - Date-grouped 2-column rich cards with metadata, stack count badges, Saved badge, and 1-tap Save
/// - Floating Multi-Select batch bar (Save Selected / Delete with explicit confirmation)
class MediaScreen extends StatelessWidget {
  const MediaScreen({super.key, required this.controller});

  final Hero5Controller controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filtered = controller.filteredMediaGroups;

    // Group by date preserving reverse chronological order
    final dateBuckets = <String, List<MediaGroup>>{};
    for (final g in filtered) {
      dateBuckets.putIfAbsent(g.dateGroupLabel, () => []).add(g);
    }

    return Stack(
      children: [
        Column(
          children: [
            // Sticky filter + Multi-Select bar
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    selected: controller.mediaFilter == MediaFilter.all,
                    onTap: () => controller.setMediaFilter(MediaFilter.all),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'Video',
                    selected: controller.mediaFilter == MediaFilter.video,
                    onTap: () => controller.setMediaFilter(MediaFilter.video),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'Photo',
                    selected: controller.mediaFilter == MediaFilter.photo,
                    onTap: () => controller.setMediaFilter(MediaFilter.photo),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: controller.isLoadingMedia ? null : () => controller.refreshMedia(),
                    icon: Icon(Icons.refresh_rounded, size: 18, color: c.text2),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Refresh SD Card',
                  ),
                  const SizedBox(width: 4),
                  _FilterChip(
                    label: controller.selectMode ? 'Done' : 'Select',
                    selected: controller.selectMode,
                    onTap: () => controller.toggleSelectMode(),
                  ),
                ],
              ),
            ),

            // Gallery Grid / Error State / Empty State
            Expanded(
              child: controller.isLoadingMedia && filtered.isEmpty
                  ? Center(child: CircularProgressIndicator(color: c.cyan))
                  : controller.mediaError != null && filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: c.red.withValues(alpha: 0.45)),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.error_outline_rounded, size: 36, color: c.red),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Could not load media from HERO5 Black',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: c.text,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    controller.mediaError!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: c.text2,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => controller.refreshMedia(),
                                        icon: const Icon(Icons.refresh_rounded, size: 16),
                                        label: const Text('Retry'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: c.cyan,
                                          foregroundColor: const Color(0xFF04131C),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        onPressed: () => showDiagnosticsSheet(context, controller),
                                        icon: const Icon(Icons.bug_report_outlined, size: 16),
                                        label: const Text('Diagnostics'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : filtered.isEmpty
                          ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_library_outlined, size: 42, color: c.text3),
                              const SizedBox(height: 10),
                              Text(
                                'No media found on HERO5 SD card',
                                style: TextStyle(color: c.text2, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: () => controller.refreshMedia(),
                                icon: const Icon(Icons.refresh_rounded, size: 16),
                                label: const Text('Refresh'),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          color: c.cyan,
                          onRefresh: () => controller.refreshMedia(),
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(
                              12,
                              10,
                              12,
                              controller.selectMode ? 90 : 20,
                            ),
                            children: [
                              for (final entry in dateBuckets.entries) ...[
                                Padding(
                                  padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
                                  child: Text(
                                    entry.key,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: c.text2,
                                    ),
                                  ),
                                ),
                                GridView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: entry.value.length,
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 10,
                                    crossAxisSpacing: 10,
                                    childAspectRatio: 1.05,
                                  ),
                                  itemBuilder: (ctx, i) => _MediaCard(
                                    group: entry.value[i],
                                    controller: controller,
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                            ],
                          ),
                        ),
            ),
          ],
        ),

        // Floating Multi-Select Batch Action Bar
        if (controller.selectMode)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.cyanBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: controller.selectedGroupIds.isEmpty
                            ? null
                            : () => controller.enqueueSelectedGroupsForDownload(),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          'Save ${controller.selectedGroupIds.length} to GoPro Album',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: c.cyan,
                          foregroundColor: const Color(0xFF04131C),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: controller.selectedGroupIds.isEmpty
                          ? null
                          : () async {
                              final files = controller.selectedFiles();
                              final ok = await showDeleteConfirmDialog(context, files.length);
                              if (ok) {
                                await controller.deleteFiles(files);
                              }
                            },
                      icon: Icon(Icons.delete_outline_rounded, color: c.red),
                      style: IconButton.styleFrom(
                        backgroundColor: c.red.withValues(alpha: 0.16),
                        padding: const EdgeInsets.all(12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.cyanDim : c.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? c.cyanBorder : c.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? c.cyan : c.text2,
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.group,
    required this.controller,
  });

  final MediaGroup group;
  final Hero5Controller controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = controller.selectedGroupIds.contains(group.id);
    final saved = controller.isGroupSaved(group);

    void openItem() {
      if (controller.selectMode) {
        controller.toggleGroupSelected(group.id);
        return;
      }
      if (group.isStack) {
        showMediaStackSheet(context: context, controller: controller, group: group);
      } else {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MediaViewerScreen(
              controller: controller,
              file: group.coverFile,
            ),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? c.cyan : c.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Thumbnail preview
          Expanded(
            child: GestureDetector(
              onTap: openItem,
              onLongPress: () => controller.toggleGroupSelected(group.id),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MediaThumbnail(file: group.coverFile),

                  // Multi-select checkbox OR stack count badge
                  if (controller.selectMode)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? c.cyan : Colors.black45,
                          border: Border.all(
                            color: selected ? c.cyan : Colors.white,
                            width: 2,
                          ),
                        ),
                        child: selected
                            ? const Icon(Icons.check, size: 14, color: Color(0xFF04131C))
                            : null,
                      ),
                    )
                  else if (group.countBadge != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xD10A0E14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          '❐ ${group.countBadge}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),

                  // Video duration pill
                  if (group.coverFile.formattedDuration != null)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          group.coverFile.formattedDuration!,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Metadata + 1-tap Save footer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: openItem,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.coverFile.filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: c.text,
                          ),
                        ),
                        Text(
                          group.formattedSize,
                          style: TextStyle(fontSize: 10, color: c.text2),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (saved)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.green.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: c.green.withValues(alpha: 0.45)),
                    ),
                    child: Icon(Icons.check_rounded, size: 14, color: c.green),
                  )
                else
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => controller.enqueueFilesForDownload(group.files),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: c.cyanDim,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: c.cyanBorder),
                      ),
                      child: Icon(Icons.download_rounded, size: 14, color: c.cyan),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
