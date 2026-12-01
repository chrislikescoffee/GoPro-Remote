import 'package:flutter/material.dart';
import '../../models/media_item.dart';

/// Displays either a real GoPro `gpMediaMetadata` HTTP thumbnail or a stylized
/// preview artwork when running in Demo Camera mode.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.file,
    this.fit = BoxFit.cover,
  });

  final MediaFile file;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (file.isDemo) {
      final colors = file.demoPalette ?? const [Color(0xFF0F4C75), Color(0xFF3282B8)];
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -12,
              bottom: -12,
              child: Icon(
                file.type == MediaType.video ? Icons.videocam_rounded : Icons.photo_camera_rounded,
                size: 64,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
            if (file.demoLabel != null)
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    file.demoLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.85),
                      shadows: const [Shadow(blurRadius: 4, color: Colors.black54)],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Image.network(
      file.thumbnailUrl,
      fit: fit,
      errorBuilder: (_, _, _) => Container(
        color: const Color(0xFF1A2230),
        alignment: Alignment.center,
        child: Icon(
          file.type == MediaType.video ? Icons.movie_outlined : Icons.image_outlined,
          color: Colors.white38,
          size: 32,
        ),
      ),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          color: const Color(0xFF151C26),
          alignment: Alignment.center,
          child: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}
