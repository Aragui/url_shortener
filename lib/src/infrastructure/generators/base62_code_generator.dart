import 'dart:math';

import '../../domain/services/code_generator.dart';

final class Base62CodeGenerator implements CodeGenerator {
  Base62CodeGenerator({this.length = 7, Random? random})
    : _random = random ?? Random.secure() {
    if (length <= 0) {
      throw ArgumentError.value(length, 'length', 'Debe ser mayor a cero');
    }
  }

  static const _alphabet =
      '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';

  final int length;
  final Random _random;

  @override
  String generate() {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }
}
