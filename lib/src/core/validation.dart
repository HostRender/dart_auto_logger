import 'exceptions.dart';

class Validate {
  static T notNull<T>(T? value, String name) {
    if (value == null) throw ValidationException('$name must not be null', field: name, invalidValue: null);
    return value;
  }

  static String notEmpty(String? value, String name) {
    notNull(value, name);
    if (value!.isEmpty) throw ValidationException('$name must not be empty', field: name, invalidValue: value);
    return value;
  }

  static List<T> listNotEmpty<T>(List<T>? list, String name) {
    notNull(list, name);
    if (list!.isEmpty) throw ValidationException('$name list must not be empty', field: name, invalidValue: list);
    return list;
  }

  static num positive(num? value, String name) {
    notNull(value, name);
    if (value! <= 0) throw ValidationException('$name must be positive, got $value', field: name, invalidValue: value);
    return value;
  }

  static num nonNegative(num? value, String name) {
    notNull(value, name);
    if (value! < 0) throw ValidationException('$name must be non-negative, got $value', field: name, invalidValue: value);
    return value;
  }

  static num inRange(num? value, String name, num min, num max) {
    notNull(value, name);
    if (value! < min || value > max) throw ValidationException('$name must be $min-$max, got $value', field: name, invalidValue: value);
    return value;
  }

  static num percentage(num? value, String name) => inRange(value, name, 0, 100);

  static String email(String? value, String name) {
    notEmpty(value, name);
    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value!)) {
      throw ValidationException('$name is not valid email', field: name, invalidValue: value);
    }
    return value;
  }

  static void isTrue(bool condition, String message, {String? field, dynamic invalidValue}) {
    if (!condition) throw ValidationException(message, field: field, invalidValue: invalidValue);
  }
}
