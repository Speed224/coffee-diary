import '../l10n/l10n.dart';
import 'altitude.dart';

/// "1800–2100 m", or "1900 m" for a single value (ADR-0042).
String altitudeLabel(AppLocalizations l10n, Altitude altitude) =>
    altitude.single
    ? l10n.altitudeSingle(altitude.minM)
    : l10n.altitudeRange(altitude.minM, altitude.maxM);
