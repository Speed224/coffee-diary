/// The icon of a brew method, stored by name (ADR-0011).
enum MethodIcon {
  /// A cup (the default).
  cup,

  /// Pour-over dripper.
  pourOver,

  /// Espresso machine.
  machine,

  /// Press (French press, AeroPress).
  press,

  /// Siphon.
  siphon,

  /// Kettle (moka).
  kettle,

  /// Drop.
  drop,

  /// Cold.
  cold;

  /// The icon called [name]; unknown or null falls back to [cup].
  static MethodIcon parse(String? name) => MethodIcon.values.firstWhere(
    (i) => i.name == name,
    orElse: () => MethodIcon.cup,
  );
}
