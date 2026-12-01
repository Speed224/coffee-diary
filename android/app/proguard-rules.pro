# Release (R8 full mode) keep rules. Guarded by test/tool/release_keep_rules_test.dart.

# ML Kit (ADR-0023): MlKitInitProvider instantiates the component registrars
# listed in the manifest by reflection through their no-arg constructor. R8
# full mode keeps the class names (library consumer rules) but drops the
# constructors, so ML Kit never registers and every recognize call fails.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
