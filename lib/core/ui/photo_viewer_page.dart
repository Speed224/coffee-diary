import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'icon_action_button.dart';
import 'tokens.dart';

/// Full-screen photo with pinch zoom (1x to 5x) and double-tap to reset.
///
/// Black in both themes (a photo looks right on black); the close button sits
/// top-start in the safe area. The screen reader label is [semanticLabel].
class PhotoViewerPage extends StatefulWidget {
  /// Creates the viewer for [file].
  const PhotoViewerPage({required this.file, this.semanticLabel, super.key});

  /// The picture.
  final File file;

  /// Screen reader label of the picture.
  final String? semanticLabel;

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  static const double _maxScale = 5;
  final _controller = TransformationController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    _controller.value = _controller.value.getMaxScaleOnAxis() > 1
        ? Matrix4.identity()
        : (Matrix4.identity()..scaleByDouble(2.5, 2.5, 1, 1));
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onDoubleTap: _toggleZoom,
            child: Semantics(
              image: true,
              label: widget.semanticLabel,
              child: InteractiveViewer(
                transformationController: _controller,
                maxScale: _maxScale,
                child: Center(
                  child: Image.file(
                    widget.file,
                    fit: BoxFit.contain,
                    cacheWidth: (size.longestSide * dpr).round(),
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.image_not_supported_outlined,
                      color: Colors.white70,
                      size: Sizes.emptyStateIcon,
                    ),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: Spacing.s,
            start: Spacing.s,
            child: SafeArea(
              child: IconActionButton(
                tonal: true,
                icon: Icons.close,
                label: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
