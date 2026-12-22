import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';

// Checks both company switches against the selected centre.
void main() {
  test('visibility uses independent switches and requires a centre', () {
    for (final enabled in [true, false]) {
      for (final internalOnly in [true, false]) {
        final options = DirectionOptions.fromJson({
          'costDirectionEnabled': enabled,
          'costDirectionInternalOnly': internalOnly,
        });
        expect(options.costDirectionEnabled, enabled);
        expect(options.costDirectionInternalOnly, internalOnly);
        expect(options.visible(null), isFalse);
        expect(options.visible('OFFICE'), enabled);
        expect(options.visible('PROJECT'), enabled && !internalOnly);
      }
    }
  });
}
