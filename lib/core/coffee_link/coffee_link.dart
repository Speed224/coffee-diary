// The coffee link, format v1 (ADR-0050): a coffee's "scheda" as an https link
// whose data sit in the URL fragment. Pure Dart; the web page has a second
// decoder kept in step by test/fixtures/coffee_link/vectors.json.

import 'dart:convert';

import '../stock/altitude.dart';
import '../stock/label_color.dart';
import '../utils/fold.dart';

part 'coffee_link_decode.dart';
part 'coffee_link_encode.dart';

/// The page every link points at; the data follow the `#`.
const String coffeeLinkBase = 'https://speed224.dev/coffee-diary/c/';

/// The format version this app writes and reads.
const int coffeeLinkVersion = 1;

/// Longest link the QR code takes (QR version 17 at level H, ADR-0051).
const int maxCoffeeLinkBytes = 280;

/// Longest link the decoder reads.
const int maxCoffeeLinkLength = 4096;

/// A catalog value in a link: a built-in key or a custom label (exactly one
/// is set).
class CoffeeLinkValue {
  /// A built-in value, by the key as stored (`ET`, `washed`).
  const CoffeeLinkValue.builtIn(String this.key) : label = null;

  /// A custom or synced value, by its label.
  const CoffeeLinkValue.custom(String this.label) : key = null;

  /// The built-in key, or null.
  final String? key;

  /// The custom label, or null.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is CoffeeLinkValue && other.key == key && other.label == label;

  @override
  int get hashCode => Object.hash(key, label);

  @override
  String toString() => key ?? '*$label';
}

/// The coffee carried by a link (format v1).
class CoffeeLink {
  /// Creates a link's coffee; [name] is required.
  const CoffeeLink({
    required this.name,
    this.roaster,
    this.origin,
    this.region,
    this.farm,
    this.altitude,
    this.process,
    this.roastLevel,
    this.varieties = const [],
    this.flavors = const [],
    this.labelColor,
  });

  /// Coffee name.
  final String name;

  /// Roaster.
  final String? roaster;

  /// Country of origin.
  final CoffeeLinkValue? origin;

  /// Region within the country.
  final String? region;

  /// Farm or producer.
  final String? farm;

  /// Growing altitude in metres.
  final Altitude? altitude;

  /// Processing method.
  final CoffeeLinkValue? process;

  /// Roast level.
  final CoffeeLinkValue? roastLevel;

  /// Varieties, in display order.
  final List<CoffeeLinkValue> varieties;

  /// Flavour notes, in display order.
  final List<CoffeeLinkValue> flavors;

  /// The chosen label colour; null = Automatic (never travels as a guess).
  final LabelColor? labelColor;
}

/// What [decodeCoffeeLink] found.
sealed class CoffeeLinkResult {
  const CoffeeLinkResult();
}

/// A readable coffee; [partial] when some field was dropped.
final class CoffeeLinkOk extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkOk(this.coffee, {this.partial = false});

  /// The coffee.
  final CoffeeLink coffee;

  /// Whether at least one field could not be read and was left out.
  final bool partial;
}

/// Not a Coffee Diary coffee link (foreign, damaged or without a name).
final class CoffeeLinkInvalid extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkInvalid();
}

/// A link of a newer format version.
final class CoffeeLinkTooNew extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkTooNew();
}
