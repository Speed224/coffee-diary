import 'package:material_ui/material_ui.dart';

import '../stock/label_color.dart';
import 'page_transitions.dart';
import 'tokens.dart';

/// Extra colors that have no `ColorScheme` role.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// Creates the extra color set.
  const AppColors({
    required this.tertiaryOutline,
    required this.warning,
    required this.warningOutline,
    required this.mapFew,
    required this.mapMany,
    required this.splitColors,
  });

  /// Border of green (tertiary) chips.
  final Color tertiaryOutline;

  /// Amber for "needs attention" (low stock); red stays for errors and actions.
  final Color warning;

  /// Border of amber (warning) chips.
  final Color warningOutline;

  /// Origins map: lightest green (fewest brews).
  final Color mapFew;

  /// Origins map: darkest green (most brews).
  final Color mapMany;

  /// Segments of the blend bar, in order of first appearance (R20): five app
  /// palette colours, not label colours, each at least 3 : 1 on the page and
  /// differing from the next in hue and lightness.
  final List<Color> splitColors;

  @override
  AppColors copyWith({
    Color? tertiaryOutline,
    Color? warning,
    Color? warningOutline,
    Color? mapFew,
    Color? mapMany,
    List<Color>? splitColors,
  }) => AppColors(
    tertiaryOutline: tertiaryOutline ?? this.tertiaryOutline,
    warning: warning ?? this.warning,
    warningOutline: warningOutline ?? this.warningOutline,
    mapFew: mapFew ?? this.mapFew,
    mapMany: mapMany ?? this.mapMany,
    splitColors: splitColors ?? this.splitColors,
  );

  @override
  AppColors lerp(AppColors? other, double t) => other == null
      ? this
      : AppColors(
          tertiaryOutline: Color.lerp(
            tertiaryOutline,
            other.tertiaryOutline,
            t,
          )!,
          warning: Color.lerp(warning, other.warning, t)!,
          warningOutline: Color.lerp(warningOutline, other.warningOutline, t)!,
          mapFew: Color.lerp(mapFew, other.mapFew, t)!,
          mapMany: Color.lerp(mapMany, other.mapMany, t)!,
          splitColors: [
            for (var i = 0; i < splitColors.length; i++)
              Color.lerp(
                splitColors[i],
                other.splitColors[i % other.splitColors.length],
                t,
              )!,
          ],
        );
}

/// The "Carta" theme: light and dark share one builder.
abstract final class AppTheme {
  /// Light theme.
  static ThemeData light() => _build(_lightScheme, _lightColors);

  /// Dark theme.
  static ThemeData dark() => _build(_darkScheme, _darkColors);

  /// The theme of [brightness] (a card that carries its own theme).
  static ThemeData of(Brightness brightness) =>
      brightness == Brightness.dark ? dark() : light();

  /// Reads the extra colors from [context]'s theme.
  static AppColors colorsOf(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;
}

const _lightColors = AppColors(
  tertiaryOutline: Color(0xFF9DB58E),
  warning: Color(0xFF8A5A00),
  warningOutline: Color(0xFFD1A45A),
  mapFew: Color(0xFFAECB9E),
  mapMany: Color(0xFF4D6B3F),
  splitColors: [
    Color(0xFFA8323A),
    Color(0xFFB7791F),
    Color(0xFF4D6B3F),
    Color(0xFF4F7A94),
    Color(0xFF7A5A48),
  ],
);
const _darkColors = AppColors(
  tertiaryOutline: Color(0xFF5D7A50),
  warning: Color(0xFFE5B867),
  warningOutline: Color(0xFF8A6A2E),
  mapFew: Color(0xFF8FB07E),
  mapMany: Color(0xFF3F5E33),
  splitColors: [
    Color(0xFFE0676D),
    Color(0xFFE5B867),
    Color(0xFF8FB07E),
    Color(0xFF6FA0BC),
    Color(0xFFD6BBA9),
  ],
);

/// The brand hex values: the only place they are written (theme and brand mark).
abstract final class BrandColors {
  /// Light paper.
  static const Color paper = Color(0xFFFAF7F2);

  /// Espresso ink on light paper.
  static const Color ink = Color(0xFF2B1E18);

  /// Cherry red on light paper.
  static const Color red = Color(0xFFA8323A);

  /// Night paper.
  static const Color nightPaper = Color(0xFF16120F);

  /// Cream ink on night paper.
  static const Color nightInk = Color(0xFFF1E9E2);

  /// Cherry red on night paper.
  static const Color nightRed = Color(0xFFE0676D);
}

/// Background and ink of one generated-label swatch (ADR-0052).
@immutable
class LabelSwatch {
  /// Creates a swatch.
  const LabelSwatch({required this.background, required this.ink});

  /// Fill of the label.
  final Color background;

  /// Text and mark colour; at least 4.5 : 1 against [background] (tested).
  final Color ink;
}

/// The swatch of [color]. A label stands for a physical label, so it keeps
/// these colours in the light and the dark app theme (like a photo).
LabelSwatch labelSwatchOf(LabelColor color) => switch (color) {
  LabelColor.paper => const LabelSwatch(
    background: Color(0xFFF3EADB),
    ink: BrandColors.ink,
  ),
  LabelColor.latte => const LabelSwatch(
    background: Color(0xFFE3CBA8),
    ink: BrandColors.ink,
  ),
  LabelColor.ochre => const LabelSwatch(
    background: Color(0xFFD9A441),
    ink: BrandColors.ink,
  ),
  LabelColor.sage => const LabelSwatch(
    background: Color(0xFFBCC9A8),
    ink: BrandColors.ink,
  ),
  LabelColor.sky => const LabelSwatch(
    background: Color(0xFFBCCFD8),
    ink: BrandColors.ink,
  ),
  LabelColor.terracotta => const LabelSwatch(
    background: Color(0xFF9E4F37),
    ink: BrandColors.paper,
  ),
  LabelColor.forest => const LabelSwatch(
    background: Color(0xFF4D6B3F),
    ink: BrandColors.paper,
  ),
  LabelColor.espresso => const LabelSwatch(
    background: Color(0xFF2B1E18),
    ink: BrandColors.nightInk,
  ),
};

final ColorScheme _lightScheme =
    ColorScheme.fromSeed(seedColor: BrandColors.red).copyWith(
      surface: BrandColors.paper,
      surfaceContainer: const Color(0xFFFFFDF9),
      onSurface: BrandColors.ink,
      onSurfaceVariant: const Color(0xFF8A7B72),
      outline: const Color(0xFFCDBFB5),
      outlineVariant: const Color(0xFFCDBFB5),
      primary: BrandColors.red,
      onPrimary: const Color(0xFFFAF7F2),
      tertiary: const Color(0xFF4D6B3F),
      secondary: const Color(0xFF5C463B),
    );

final ColorScheme _darkScheme =
    ColorScheme.fromSeed(
      seedColor: const Color(0xFFE0676D),
      brightness: Brightness.dark,
    ).copyWith(
      surface: BrandColors.nightPaper,
      surfaceContainer: const Color(0xFF201A16),
      onSurface: BrandColors.nightInk,
      onSurfaceVariant: const Color(0xFF9C8D84),
      outline: const Color(0xFF4A3B33),
      outlineVariant: const Color(0xFF4A3B33),
      primary: BrandColors.nightRed,
      onPrimary: const Color(0xFF2A0C0E),
      tertiary: const Color(0xFFAFCB9F),
      secondary: const Color(0xFFD5C3B8),
    );

/// What covers the page behind a dialog or a sheet.
const _barrier = Colors.black54;

ThemeData _build(ColorScheme scheme, AppColors colors) {
  const stadium = StadiumBorder();
  const cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(Radii.card)),
  );
  const minSize = Size(Sizes.minTouch, Sizes.minTouch);
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.field),
  );
  WidgetStateProperty<Color?> selectedSecondary() =>
      WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? scheme.secondary : null,
      );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    pageTransitionsTheme: appPageTransitions(),
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: stadium, minimumSize: minSize),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: stadium, minimumSize: minSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: stadium, minimumSize: minSize),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: stadium, minimumSize: minSize),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: stadium,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
    chipTheme: ChipThemeData(
      shape: stadium,
      side: BorderSide(color: scheme.outline),
    ),
    cardTheme: CardThemeData(
      shape: cardShape,
      color: scheme.surfaceContainer,
      elevation: 0,
      margin: EdgeInsets.zero,
    ),
    // The library's own default is lighter since material_ui 1.12.
    dialogTheme: const DialogThemeData(barrierColor: _barrier),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainer,
      modalBarrierColor: _barrier,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.card)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: cardShape,
      color: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: const WidgetStatePropertyAll(cardShape),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        shape: const WidgetStatePropertyAll(cardShape),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: field,
      enabledBorder: field.copyWith(
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: Sizes.navBar,
      backgroundColor: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: 0.12),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => base.textTheme.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onSecondary
            : scheme.outline,
      ),
      trackColor: selectedSecondary(),
    ),
    radioTheme: RadioThemeData(fillColor: selectedSecondary()),
    checkboxTheme: CheckboxThemeData(
      fillColor: selectedSecondary(),
      checkColor: WidgetStatePropertyAll(scheme.onSecondary),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(stadium),
        minimumSize: const WidgetStatePropertyAll(minSize),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outline)),
        foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.secondary.withValues(alpha: 0.16)
              : Colors.transparent,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: Spacing.s,
      iconColor: scheme.secondary,
    ),
  );
}
