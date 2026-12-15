import 'package:vm_service/vm_service.dart';

final _identifier = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');

/// Expressions a member access or an index can follow as they are: names,
/// and chains of `.member`, `[index]` and calls on them.
final _postfixExpression = RegExp(
  r'^[A-Za-z_$][A-Za-z0-9_$]*(\.[A-Za-z_$][A-Za-z0-9_$]*|\[[^\[\]]*\]|\([^()]*\))*$',
);

/// Whether [name] is a Dart identifier, such as `count`, `_cache` or `$1`.
bool isDartIdentifier(String name) => _identifier.hasMatch(name);

/// [expression] ready to be followed by `.member` or `[index]`: in
/// parentheses unless it is a name or a chain of member accesses already.
String postfixable(String expression) {
  final trimmed = expression.trim();
  return switch (_postfixExpression.hasMatch(trimmed)) {
    true => trimmed,
    false => '($trimmed)',
  };
}

/// How Dart code reads [field] of an object or a record: its name, or `$1`
/// for a record's first positional field. Null when it has neither.
String? fieldAccessName(BoundField field) {
  return switch (field.name) {
    final int position => '\$$position',
    final String name when name.isNotEmpty => name,
    _ => field.decl?.name,
  };
}

/// `parent.member`, or null when either can't be written as Dart.
String? memberEvaluateName(String? parent, String? member) {
  if (parent == null || member == null || !isDartIdentifier(member)) {
    return null;
  }

  return '${postfixable(parent)}.$member';
}

/// `parent[index]` for a list, `parent.elementAt(index)` for a set.
String? elementEvaluateName(
  String? parent,
  int index, {
  required bool isSet,
}) {
  if (parent == null) {
    return null;
  }

  return switch (isSet) {
    true => '${postfixable(parent)}.elementAt($index)',
    false => '${postfixable(parent)}[$index]',
  };
}

/// `parent[key]` for a map entry whose key Dart code can write as a
/// literal, else null.
String? mapEntryEvaluateName(String? parent, Object? key) {
  if (parent == null) {
    return null;
  }

  return switch (mapKeyLiteral(key)) {
    final literal? => '${postfixable(parent)}[$literal]',
    null => null,
  };
}

/// [key] as a Dart literal: null, a bool, a number or a string. Null for
/// any other key, such as an object or a string the VM cut short.
String? mapKeyLiteral(Object? key) {
  if (key is! InstanceRef) {
    return null;
  }

  final value = key.valueAsString;
  return switch (key.kind) {
    InstanceKind.kNull => 'null',
    InstanceKind.kBool || InstanceKind.kInt => value,
    InstanceKind.kDouble => _doubleLiteral(value),
    InstanceKind.kString => _wholeStringLiteral(key),
    _ => null,
  };
}

String? _wholeStringLiteral(InstanceRef key) {
  final value = key.valueAsString;
  if (value == null || key.valueAsStringIsTruncated == true) {
    return null;
  }

  return dartStringLiteral(value);
}

String? _doubleLiteral(String? value) {
  return switch (value) {
    'Infinity' => 'double.infinity',
    '-Infinity' => '-double.infinity',
    'NaN' || null => null,
    final number => number,
  };
}

/// [text] as a single-quoted Dart string literal.
String dartStringLiteral(String text) {
  final buffer = StringBuffer("'");
  for (final rune in text.runes) {
    buffer.write(_escapeRune(rune));
  }
  buffer.write("'");
  return buffer.toString();
}

String _escapeRune(int rune) {
  return switch (rune) {
    0x5C => r'\\',
    0x27 => r"\'",
    0x24 => r'\$',
    0x0A => r'\n',
    0x0D => r'\r',
    0x09 => r'\t',
    0x08 => r'\b',
    0x0C => r'\f',
    0x0B => r'\v',
    < 0x20 || 0x7F => '\\x${rune.toRadixString(16).padLeft(2, '0')}',
    _ => String.fromCharCode(rune),
  };
}
