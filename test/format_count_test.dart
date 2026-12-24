import 'package:flutter_test/flutter_test.dart';
import 'package:dalanhai_app/utils/format_count.dart';

void main() {
  group('formatCompactCount 抖音计数规则', () {
    test('万以下直接展示', () {
      expect(formatCompactCount(0), '0');
      expect(formatCompactCount(9), '9');
      expect(formatCompactCount(9999), '9999');
    });
    test('万级四舍五入 1 位小数', () {
      expect(formatCompactCount(10000), '1万');
      expect(formatCompactCount(12499), '1.2万');
      expect(formatCompactCount(12500), '1.3万');
      expect(formatCompactCount(14999), '1.5万');
      expect(formatCompactCount(99999), '10万');
      expect(formatCompactCount(999999), '100万');
    });
    test('负数/异常兜底', () {
      expect(formatCompactCount(-1), '0');
      expect(formatCompactCount(-99999), '0');
    });
  });
}
