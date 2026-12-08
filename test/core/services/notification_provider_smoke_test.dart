import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/services/notification_service.dart';

void main() {
  test('the toast service provider hands out one service and accepts a value override',
      () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(notificationServiceProvider),
        same(container.read(notificationServiceProvider)));

    final fake = NotificationService();
    final overridden = ProviderContainer(
      overrides: [
        notificationServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(overridden.dispose);
    expect(overridden.read(notificationServiceProvider), same(fake));
  });
}
