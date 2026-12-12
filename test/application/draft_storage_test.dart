import 'package:flutter_test/flutter_test.dart';

import '../support/controller_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a keystroke draft does not rewrite the account snapshot', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    await h.controller.saveVehicle(car(accountA), initialKm: 80000);
    final snapshot = h.storage[accountA]!['garage'];
    expect(snapshot, isNotNull);
    await h.controller.saveDraft('fuel:car:new', {'amount': '1.000'});
    await h.controller.saveDraft('fuel:car:new', {'amount': '1.000,5'});
    expect(identical(h.storage[accountA]!['garage'], snapshot), isTrue);
    expect(snapshot!.containsKey('drafts'), isFalse);
    expect(h.storage[accountA]!['drafts'], {
      'fuel:car:new': {'amount': '1.000,5'},
    });
  });

  test('drafts kept inside an older snapshot move to their own key', () async {
    final h = Harness();
    addTearDown(h.close);
    h.storage[accountA] = {
      'garage': {
        'drafts': {
          'fuel:car:new': {'amount': '500'},
        },
      },
    };
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    expect(h.controller.readDraft('fuel:car:new'), {'amount': '500'});
    // The next snapshot no longer carries drafts; they must survive it.
    await h.controller.selectVehicle('car');
    await h.controller.signOut();
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    expect(h.controller.readDraft('fuel:car:new'), {'amount': '500'});
  });
}
