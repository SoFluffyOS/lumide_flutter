import 'package:lumide_flutter/src/services/debug_evaluate_names.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';

void main() {
  InstanceRef key(String kind, String? value, {bool truncated = false}) {
    return InstanceRef(
      id: 'objects/key',
      kind: kind,
      valueAsString: value,
      valueAsStringIsTruncated: truncated,
    );
  }

  group('fieldAccessName', () {
    test('names a record\'s positional fields like Dart code reads them', () {
      expect(fieldAccessName(BoundField(name: 1)), r'$1');
      expect(fieldAccessName(BoundField(name: 2)), r'$2');
      expect(fieldAccessName(BoundField(name: 'label')), 'label');
    });

    test('falls back to the field declaration', () {
      final declared = BoundField(
        decl: FieldRef(
          id: 'fields/size',
          name: 'size',
          owner: null,
          declaredType: null,
          isConst: false,
          isFinal: true,
          isStatic: false,
        ),
      );

      expect(fieldAccessName(declared), 'size');
      expect(fieldAccessName(BoundField()), isNull);
    });
  });

  group('memberEvaluateName', () {
    test('accesses fields, private fields and record fields', () {
      expect(memberEvaluateName('box', 'size'), 'box.size');
      expect(memberEvaluateName('box', '_cache'), 'box._cache');
      expect(memberEvaluateName('pair', r'$1'), r'pair.$1');
      expect(memberEvaluateName('a.b[0]', 'c'), 'a.b[0].c');
    });

    test('wraps an expression that a member access would change', () {
      expect(memberEvaluateName('a ?? b', 'size'), '(a ?? b).size');
      expect(memberEvaluateName('-count', 'isEven'), '(-count).isEven');
    });

    test('gives nothing without a parent or a valid name', () {
      expect(memberEvaluateName(null, 'size'), isNull);
      expect(memberEvaluateName('box', null), isNull);
      expect(memberEvaluateName('box', 'not a name'), isNull);
    });
  });

  group('elementEvaluateName', () {
    test('indexes lists and reads sets by position', () {
      expect(elementEvaluateName('items', 2, isSet: false), 'items[2]');
      expect(elementEvaluateName('ids', 1, isSet: true), 'ids.elementAt(1)');
      expect(elementEvaluateName(null, 0, isSet: false), isNull);
    });
  });

  group('mapEntryEvaluateName', () {
    test('writes literal keys', () {
      expect(mapEntryEvaluateName('m', key(InstanceKind.kInt, '-3')), 'm[-3]');
      expect(mapEntryEvaluateName('m', key(InstanceKind.kBool, 'true')),
          'm[true]');
      expect(
          mapEntryEvaluateName('m', key(InstanceKind.kNull, null)), 'm[null]');
      expect(mapEntryEvaluateName('m', key(InstanceKind.kDouble, '2.5')),
          'm[2.5]');
      expect(mapEntryEvaluateName('m', key(InstanceKind.kDouble, 'Infinity')),
          'm[double.infinity]');
      expect(mapEntryEvaluateName('m', key(InstanceKind.kString, 'name')),
          "m['name']");
    });

    test('escapes string keys', () {
      expect(
        mapEntryEvaluateName('m', key(InstanceKind.kString, 'it\'s \$1\n\\')),
        r"m['it\'s \$1\n\\']",
      );
      expect(dartStringLiteral('\x00é😀'), "'\\x00é😀'");
    });

    test('gives nothing for keys it can\'t write', () {
      expect(
        mapEntryEvaluateName('m', key(InstanceKind.kPlainInstance, null)),
        isNull,
      );
      expect(
        mapEntryEvaluateName(
          'm',
          key(InstanceKind.kString, 'abc', truncated: true),
        ),
        isNull,
      );
      expect(
          mapEntryEvaluateName('m', key(InstanceKind.kDouble, 'NaN')), isNull);
      expect(mapEntryEvaluateName(null, key(InstanceKind.kInt, '1')), isNull);
    });
  });
}
