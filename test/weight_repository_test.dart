import 'package:flutter_test/flutter_test.dart';
import 'package:lifelens/features/weight/weight_repository.dart';

void main() {
  test(
    'weight values keep two decimal places without showing false precision',
    () {
      expect(WeightRepository.gramsFromKilograms(72.45), 72450);
      expect(WeightRepository.formatGrams(72450), '72.45');
      expect(WeightRepository.formatGrams(72400), '72.4');
      expect(() => WeightRepository.gramsFromKilograms(0), throwsArgumentError);
    },
  );
}
