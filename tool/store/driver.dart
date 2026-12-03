// Host side of `flutter drive` for tool/store/screenshots.dart: waits for the
// test result. The screenshots themselves are taken by capture_screenshots.sh.
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
