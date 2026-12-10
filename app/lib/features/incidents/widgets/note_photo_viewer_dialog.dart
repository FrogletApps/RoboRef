import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../../../core/l10n/l10n.dart';

class NotePhotoViewerDialog extends StatefulWidget {
  final List<Uint8List> photos;
  final int initialIndex;

  const NotePhotoViewerDialog({
    super.key,
    required this.photos,
    this.initialIndex = 0,
  });

  static Future<void> show(
    BuildContext context, {
    required List<Uint8List> photos,
    int initialIndex = 0,
  }) {
    if (photos.isEmpty) return Future.value();
    final safeIndex = initialIndex.clamp(0, photos.length - 1);
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => NotePhotoViewerDialog(
        photos: photos,
        initialIndex: safeIndex,
      ),
    );
  }

  @override
  State<NotePhotoViewerDialog> createState() => _NotePhotoViewerDialogState();
}

class _NotePhotoViewerDialogState extends State<NotePhotoViewerDialog> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.photos.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photos.length;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: total,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (context, index) {
                return Center(
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 4.0,
                    child: Image.memory(
                      widget.photos[index],
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      semanticLabel: context.l10n.incidentsPhotoViewerTitle(index + 1, total),
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 8,
              left: 12,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        context.l10n.incidentsPhotoViewerTitle(_currentIndex + 1, total),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: context.l10n.commonClose,
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (total > 1)
              Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_currentIndex > 0)
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: Colors.white),
                        tooltip: context.l10n.incidentsPreviousPhotoTooltip,
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        onPressed: () {
                          _pageController.previousPage(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                          );
                        },
                      ),
                    const SizedBox(width: 12),
                    if (_currentIndex < total - 1)
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: Colors.white),
                        tooltip: context.l10n.incidentsNextPhotoTooltip,
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        onPressed: () {
                          _pageController.nextPage(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                          );
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
