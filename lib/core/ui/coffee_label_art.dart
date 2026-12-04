import 'package:material_ui/material_ui.dart';

import '../stock/label_color.dart';
import 'coffee_mark.dart';
import 'theme.dart';
import 'tokens.dart';

/// What a generated label shows (ADR-0052); built from a coffee by
/// `coffeeLabelData`, already localized.
@immutable
class CoffeeLabelData {
  /// Creates label data; blank optional lines must be null.
  const CoffeeLabelData({
    required this.name,
    required this.color,
    this.roaster,
    this.origin,
  });

  /// Coffee name.
  final String name;

  /// Roaster, if known.
  final String? roaster;

  /// Flag emoji and country, or the country alone.
  final String? origin;

  /// Background swatch (the effective colour, never "Automatic").
  final LabelColor color;
}

/// The generated "label" picture of a coffee without a photo: name, roaster
/// and origin on a coloured card.
///
/// One widget, three layouts chosen by the available size: **compact**
/// (shortest side under [compactBelow] dp: the initials), **band** (wider than
/// [bandAspect]: text left, mark right) and **full** (a paper label with a
/// hairline frame). It is a picture: fixed text sizes, no text scaling, text
/// shrinks to fit and never overflows. Colours are the swatch only.
class CoffeeLabelArt extends StatelessWidget {
  /// Creates the label.
  const CoffeeLabelArt({required this.data, this.semanticLabel, super.key});

  /// Shortest side under which only the initials are drawn.
  static const double compactBelow = 96;

  /// Width over height above which the band layout is used.
  static const double bandAspect = 1.8;

  /// What to draw.
  final CoffeeLabelData data;

  /// Screen reader label; null leaves the picture unlabelled.
  final String? semanticLabel;

  /// Up to two initials of [name] (first letter of the first two words).
  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words
        .take(2)
        .map((w) => String.fromCharCode(w.runes.first).toUpperCase())
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final swatch = labelSwatchOf(data.color);
    final picture = MediaQuery.withNoTextScaling(
      child: ColoredBox(
        color: swatch.background,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth, h = c.maxHeight;
            if (w.isFinite && h.isFinite) {
              if (w < compactBelow || h < compactBelow) {
                return _Compact(data: data, swatch: swatch);
              }
              if (w / h > bandAspect) {
                return _Band(data: data, swatch: swatch);
              }
            }
            return _Full(data: data, swatch: swatch);
          },
        ),
      ),
    );
    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: picture,
    );
  }
}

TextStyle _style(
  BuildContext context,
  LabelSwatch swatch,
  double size,
  FontWeight weight,
) => (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
  color: swatch.ink,
  fontSize: size,
  fontWeight: weight,
  height: 1.2,
);

/// The text block (origin, name, roaster) shrunk to fit its box.
class _Lines extends StatelessWidget {
  const _Lines({
    required this.data,
    required this.swatch,
    required this.nameSize,
    required this.smallSize,
    required this.nameLines,
    required this.alignment,
  });

  final CoffeeLabelData data;
  final LabelSwatch swatch;
  final double nameSize;
  final double smallSize;
  final int nameLines;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final small = _style(context, swatch, smallSize, FontWeight.w500);
    final cross = alignment == Alignment.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final align = alignment == Alignment.center
        ? TextAlign.center
        : TextAlign.start;
    return LayoutBuilder(
      builder: (context, c) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: SizedBox(
          width: c.maxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: cross,
            children: [
              if (data.origin != null)
                Text(
                  data.origin!,
                  style: small,
                  textAlign: align,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
                child: Text(
                  data.name,
                  style: _style(context, swatch, nameSize, FontWeight.w800),
                  textAlign: align,
                  maxLines: nameLines,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (data.roaster != null)
                Text(
                  data.roaster!,
                  style: small,
                  textAlign: align,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

CoffeeMarkColors _markColors(LabelSwatch swatch) => CoffeeMarkColors(
  ink: swatch.ink.withValues(alpha: 0.8),
  accent: swatch.ink,
);

class _Compact extends StatelessWidget {
  const _Compact({required this.data, required this.swatch});

  final CoffeeLabelData data;
  final LabelSwatch swatch;

  @override
  Widget build(BuildContext context) {
    final initials = CoffeeLabelArt.initialsOf(data.name);
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide.isFinite
            ? c.biggest.shortestSide
            : CoffeeLabelArt.compactBelow;
        if (initials.isEmpty) {
          return Center(
            child: CoffeeMark(size: side * 0.5, colors: _markColors(swatch)),
          );
        }
        return Center(
          child: Text(
            initials,
            maxLines: 1,
            style: _style(
              context,
              swatch,
              side * 0.38,
              FontWeight.w800,
            ).copyWith(height: 1),
          ),
        );
      },
    );
  }
}

class _Band extends StatelessWidget {
  const _Band({required this.data, required this.swatch});

  final CoffeeLabelData data;
  final LabelSwatch swatch;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final mark = (c.maxHeight * 0.5).clamp(32.0, 72.0);
        return Padding(
          padding: const EdgeInsets.all(Spacing.m),
          child: Row(
            children: [
              Expanded(
                child: _Lines(
                  data: data,
                  swatch: swatch,
                  nameSize: 22,
                  smallSize: 13,
                  nameLines: 2,
                  alignment: Alignment.centerLeft,
                ),
              ),
              const SizedBox(width: Spacing.m),
              CoffeeMark(size: mark, colors: _markColors(swatch)),
            ],
          ),
        );
      },
    );
  }
}

class _Full extends StatelessWidget {
  const _Full({required this.data, required this.swatch});

  final CoffeeLabelData data;
  final LabelSwatch swatch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Spacing.s + Spacing.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: swatch.ink.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(Radii.field - Spacing.xs),
        ),
        child: Stack(
          children: [
            Positioned(
              top: Spacing.s,
              right: Spacing.s,
              child: CoffeeMark(size: 28, colors: _markColors(swatch)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.m,
                Spacing.l + Spacing.s,
                Spacing.m,
                Spacing.m,
              ),
              child: _Lines(
                data: data,
                swatch: swatch,
                nameSize: 28,
                smallSize: 14,
                nameLines: 3,
                alignment: Alignment.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
