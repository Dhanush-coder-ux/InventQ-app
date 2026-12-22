import 'package:integration_test/integration_test.dart';

import '../test/m6_live_gateway_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerM6LiveTest(onDevice: true);
}
