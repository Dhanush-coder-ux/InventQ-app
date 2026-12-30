import 'package:integration_test/integration_test.dart';

import '../test/live_reg_20261228_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerLiveReg20261228(onDevice: true);
}
