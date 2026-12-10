import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';
import '../../../database/app_database.dart';
import '../services/photo_constants.dart';
import '../state/incident_controller.dart';
import 'note_photo_viewer_dialog.dart';

class NotePhotoStrip extends ConsumerStatefulWidget {
  final IncidentNote note;
  final double thumbnailSize;

  const NotePhotoStrip({
    super.key,
    required this.note,
    this.thumbnailSize = 64,
  });

  @override
  ConsumerState<NotePhotoStrip> createState() => _NotePhotoStripState();
}

class _NotePhotoStripState extends ConsumerState<NotePhotoStrip> {
  final Set<String> _retryingIds = {};

  @override
  Widget build(BuildContext context) {
    final photoIds = parsePhotoIdsList(widget.note.photoIdsJson);
    if (photoIds.isEmpty) {
      return const SizedBox.shrink();
    }

    final photosAsync = ref.watch(notePhotosProvider(widget.note.id));
    final photos = photosAsync.value ?? const <NotePhoto>[];
    final photosById = {for (final p in photos) p.id: p};

    // Ordered list matching note.photoIdsJson
    final orderedItems = photoIds.map((id) => (id: id, photo: photosById[id])).toList();

    final loadedBytes = <Uint8List>[];
    final loadedIndexById = <String, int>{};
    for (final item in orderedItems) {
      final bytes = item.photo?.bytes;
      if (bytes != null && bytes.isNotEmpty) {
        loadedIndexById[item.id] = loadedBytes.length;
        loadedBytes.add(bytes);
      }
    }

    final colorScheme = Theme.of(context).colorScheme;
    final size = widget.thumbnailSize;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: size,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: orderedItems.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = orderedItems[index];
            final photo = item.photo;
            final bytes = photo?.bytes;

            if (bytes != null && bytes.isNotEmpty) {
              final viewerIdx = loadedIndexById[item.id] ?? 0;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  key: ValueKey('note_photo_thumb_${item.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => NotePhotoViewerDialog.show(
                    context,
                    photos: loadedBytes,
                    initialIndex: viewerIdx,
                  ),
                  child: Semantics(
                    button: true,
                    image: true,
                    label: context.l10n.incidentsPhotoAttachmentSemantics(
                      index + 1,
                      orderedItems.length,
                    ),
                    excludeSemantics: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            if (photo?.serverExpired == true) {
              return Semantics(
                container: true,
                label: context.l10n.incidentsPhotoExpiredSemantics(
                  index + 1,
                  orderedItems.length,
                ),
                excludeSemantics: true,
                child: Container(
                  key: ValueKey('note_photo_expired_${item.id}'),
                  width: size,
                  height: size,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.image_not_supported_outlined,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.incidentsPhotoExpiredLabel,
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            }

            final isRetrying = _retryingIds.contains(item.id);
            return InkWell(
              key: ValueKey('note_photo_pending_${item.id}'),
              borderRadius: BorderRadius.circular(10),
              onTap: isRetrying
                  ? null
                  : () async {
                      setState(() => _retryingIds.add(item.id));
                      try {
                        await ref
                            .read(incidentControllerProvider.notifier)
                            .retryDownloadPhoto(item.id);
                      } finally {
                        if (mounted) {
                          setState(() => _retryingIds.remove(item.id));
                        }
                      }
                    },
              child: Semantics(
                button: true,
                label: context.l10n.incidentsPhotoPendingSemantics(
                  index + 1,
                  orderedItems.length,
                ),
                excludeSemantics: true,
                child: Container(
                  width: size,
                  height: size,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isRetrying)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          Icons.cloud_download_outlined,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.incidentsPhotoTapToRetry,
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
