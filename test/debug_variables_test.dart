import 'dart:async';

import 'package:lumide_flutter/src/services/debug_variables.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';

void main() {
  late _FakeVmService service;
  late DebugVariables variables;

  setUp(() {
    service = _FakeVmService();
    variables = DebugVariables(
      service: () => service,
      isolateId: () => 'isolates/1',
      logError: (message, [error]) async {},
    );
  });

  group('variables references', () {
    test('a local expands to its own fields, not another frame\'s locals',
        () async {
      service.stack = Stack(
        frames: [
          _frame(0, [_local('first', _object('objects/a'))]),
          _frame(1, [_local('second', _int(2))]),
          _frame(2, [_local('third', _int(3))]),
        ],
      );
      service.objects['objects/a'] = Instance(
        id: 'objects/a',
        kind: InstanceKind.kPlainInstance,
        classRef: ClassRef(id: 'classes/Box', name: 'Box'),
        fields: [BoundField(name: 'size', value: _int(7))],
      );

      final frames = await variables.getStackFrames();
      final scopeIds = <int>[
        for (final frame in frames)
          for (final scope in await variables.getScopes(frame.id)) scope.id,
      ];
      final locals = await variables.getVariables(scopeIds.first);
      final reference = locals.single.variablesReference;

      expect(reference, isNotNull);
      expect(scopeIds, isNot(contains(reference)));
      final children = await variables.getVariables(reference ?? 0);
      expect(children.map((child) => child.name), ['size']);
      expect(children.single.value, '7');
    });

    test('gives a frame the same scope id until the next stop', () async {
      service.stack = Stack(
        frames: [
          _frame(0, [_local('value', _int(1))]),
        ],
      );

      await variables.getStackFrames();
      final first = await variables.getScopes(0);
      final second = await variables.getScopes(0);

      expect(second.single.id, first.single.id);
    });

    test('never reuses a reference after the isolate resumes', () async {
      service.stack = Stack(
        frames: [
          _frame(0, [_local('box', _object('objects/a'))]),
        ],
      );
      service.objects['objects/a'] = Instance(
        id: 'objects/a',
        kind: InstanceKind.kPlainInstance,
        fields: [BoundField(name: 'size', value: _int(7))],
      );

      await variables.getStackFrames();
      final oldScope = (await variables.getScopes(0)).single.id;
      final oldLocals = await variables.getVariables(oldScope);
      final oldReference = oldLocals.single.variablesReference ?? 0;

      variables.clear();
      await variables.getStackFrames();
      final newScope = (await variables.getScopes(0)).single.id;
      final newLocals = await variables.getVariables(newScope);
      final newReference = newLocals.single.variablesReference ?? 0;

      expect(await variables.getVariables(oldScope), isEmpty);
      expect(await variables.getVariables(oldReference), isEmpty);
      expect(newScope, greaterThan(oldReference));
      expect(newReference, greaterThan(newScope));
    });
  });
}

Frame _frame(int index, List<BoundVariable> locals) {
  return Frame(
    index: index,
    vars: locals,
    location: SourceLocation(
      script: ScriptRef(id: 'scripts/$index', uri: 'package:app/main.dart'),
      line: 10 + index,
      column: 1,
    ),
  );
}

BoundVariable _local(String name, InstanceRef value) {
  return BoundVariable(name: name, value: value);
}

InstanceRef _int(int value) {
  return InstanceRef(
    id: 'objects/int-$value',
    kind: InstanceKind.kInt,
    classRef: ClassRef(id: 'classes/int', name: 'int'),
    valueAsString: '$value',
  );
}

InstanceRef _object(String id) {
  return InstanceRef(
    id: id,
    kind: InstanceKind.kPlainInstance,
    classRef: ClassRef(id: 'classes/Box', name: 'Box'),
  );
}

class _FakeVmService implements VmService {
  Stack stack = Stack(frames: const []);
  final Map<String, Obj> objects = {};

  @override
  Future<Stack> getStack(
    String isolateId, {
    int? limit,
    String? idZoneId,
  }) async {
    return stack;
  }

  @override
  Future<Obj> getObject(
    String isolateId,
    String objectId, {
    int? offset,
    int? count,
    String? idZoneId,
  }) async {
    final object = objects[objectId];
    if (object == null) {
      throw RPCError('getObject', 113, 'Unknown object');
    }
    return object;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
