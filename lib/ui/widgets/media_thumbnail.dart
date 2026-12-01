import 'package:flutter/material.dart';
import '../../models/media_item.dart';

/// Displays GoPro `gpMediaMetadata` HTTP thumbnails with clean loading & fallback states.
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
