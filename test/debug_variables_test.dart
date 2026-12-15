import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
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

  group('evaluate names', () {
    Future<List<LumideDebugVariable>> childrenOf(Instance object) async {
      service.stack = Stack(
        frames: [
          _frame(0, [
            _local('value', _object(object.id ?? '', kind: object.kind)),
            _local(':sync_op', _int(0)),
          ]),
        ],
      );
      service.objects[object.id ?? ''] = object;

      await variables.getStackFrames();
      final scope = (await variables.getScopes(0)).single.id;
      final locals = await variables.getVariables(scope);
      expect(locals.first.evaluateName, 'value');
      expect(locals.last.evaluateName, isNull);

      return variables.getVariables(locals.first.variablesReference ?? 0);
    }

    test('names record fields', () async {
      final children = await childrenOf(
        Instance(
          id: 'objects/record',
          kind: InstanceKind.kRecord,
          fields: [
            BoundField(name: 1, value: _int(1)),
            BoundField(name: 'label', value: _int(2)),
          ],
        ),
      );

      expect(children.map((child) => child.name), [r'$1', 'label']);
      expect(
        children.map((child) => child.evaluateName),
        [r'value.$1', 'value.label'],
      );
    });

    test('names set elements by position', () async {
      final children = await childrenOf(
        Instance(
          id: 'objects/set',
          kind: InstanceKind.kSet,
          elements: [_int(10), _int(20)],
        ),
      );

      expect(
        children.map((child) => child.evaluateName),
        ['value.elementAt(0)', 'value.elementAt(1)'],
      );
    });

    test('names map entries with literal keys only', () async {
      final children = await childrenOf(
        Instance(
          id: 'objects/map',
          kind: InstanceKind.kMap,
          associations: [
            MapAssociation(
              key: InstanceRef(
                id: 'objects/key',
                kind: InstanceKind.kString,
                valueAsString: 'name',
              ),
              value: _int(1),
            ),
            MapAssociation(key: _object('objects/box'), value: _int(2)),
          ],
        ),
      );

      expect(children.map((child) => child.name),
          ["['name']", '[Instance of Box]']);
      expect(
        children.map((child) => child.evaluateName),
        ["value['name']", null],
      );
    });
  });

  group('strings', () {
    InstanceRef preview(String id, int length) {
      return InstanceRef(
        id: id,
        kind: InstanceKind.kString,
        classRef: ClassRef(id: 'classes/String', name: 'String'),
        valueAsString: 'x' * 128,
        valueAsStringIsTruncated: true,
        length: length,
      );
    }

    test('sends a huge string cut short, with its length', () async {
      final text = 'x' * 1000000;
      service.objects['objects/big'] = Instance(
        id: 'objects/big',
        kind: InstanceKind.kString,
        valueAsString: text,
        length: text.length,
      );
      service.onEvaluate =
          (frameIndex, expression) async => preview('objects/big', text.length);

      final result = await variables.evaluate('big');

      expect(
          service.requestedCounts, [DebugVariables.maxDisplayedStringLength]);
      expect(
        result?.result,
        '${'x' * DebugVariables.maxDisplayedStringLength}… (1000000 characters)',
      );
    });

    test('sends a string longer than the preview whole when it fits', () async {
      final text = 'y' * 500;
      service.objects['objects/medium'] = Instance(
        id: 'objects/medium',
        kind: InstanceKind.kString,
        valueAsString: text,
        length: text.length,
      );
      service.onEvaluate = (frameIndex, expression) async =>
          preview('objects/medium', text.length);

      final result = await variables.evaluate('medium');

      expect(result?.result, text);
    });

    test('marks the preview cut short when the rest can\'t be read', () async {
      service.onEvaluate =
          (frameIndex, expression) async => preview('objects/gone', 300);

      final result = await variables.evaluate('gone');

      expect(result?.result, '${'x' * 128}… (300 characters)');
    });
  });

  group('evaluate', () {
    test('lets a structured value expand until the isolate resumes', () async {
      service.objects['objects/a'] = Instance(
        id: 'objects/a',
        kind: InstanceKind.kPlainInstance,
        fields: [BoundField(name: 'size', value: _int(7))],
      );
      service.onEvaluate =
          (frameIndex, expression) async => _object('objects/a');

      final first = await variables.evaluate('a ?? b');
      final children = await variables.getVariables(
        first?.variablesReference ?? 0,
      );

      expect(children.single.value, '7');
      expect(children.single.evaluateName, '(a ?? b).size');

      variables.clear();
      final second = await variables.evaluate('a ?? b');

      expect(await variables.getVariables(first?.variablesReference ?? 0),
          isEmpty);
      expect(second?.variablesReference,
          greaterThan(first?.variablesReference ?? 0));
      expect(
        await variables.getVariables(second?.variablesReference ?? 0),
        hasLength(1),
      );
    });

    test('gives a plain value no reference', () async {
      service.onEvaluate = (frameIndex, expression) async => _int(3);

      final result = await variables.evaluate('1 + 2');

      expect(result?.result, '3');
      expect(result?.variablesReference, isNull);
    });

    test('answers a compile error with the compiler\'s message', () async {
      service.onEvaluate = (frameIndex, expression) async {
        throw RPCError.withDetails(
          'evaluateInFrame',
          113,
          'Expression compilation error',
          details: 'org-dartlang-debug:synthetic_debug_expression:1:1: '
              "Error: Undefined name 'nope'.\nnope\n^^^^",
        );
      };

      final result = await variables.evaluate('nope');

      expect(result?.result, "Undefined name 'nope'.");
      expect(result?.type, DebugVariables.evaluationErrorType);
    });

    test('answers an expression that throws with what it threw', () async {
      service.onEvaluate = (frameIndex, expression) async => ErrorRef(
            id: 'objects/error',
            kind: ErrorKind.kUnhandledException,
            message: 'Unhandled exception:\nBad state: boom\n'
                '#0      Eval ()\n'
                '#1      work (file:///app/main.dart:10:3)\n'
                '<asynchronous suspension>\n',
          );

      final result = await variables.evaluate('throw StateError("boom")');

      expect(result?.result, 'Bad state: boom');
      expect(result?.type, DebugVariables.evaluationErrorType);
    });

    test('answers other failures with the VM\'s reason', () async {
      service.onEvaluate = (frameIndex, expression) async {
        throw RPCError('evaluateInFrame', 106, 'Isolate must be paused');
      };

      final result = await variables.evaluate('value');

      expect(result?.result, 'Isolate must be paused');
      expect(result?.type, DebugVariables.evaluationErrorType);
    });

    test('fails an expression that runs too long', () async {
      final slow = DebugVariables(
        service: () => service,
        isolateId: () => 'isolates/1',
        logError: (message, [error]) async {},
        evaluationTimeout: const Duration(milliseconds: 10),
      );
      service.onEvaluate =
          (frameIndex, expression) => Completer<Response>().future;

      final result = await slow.evaluate('while (true) {}');

      expect(result?.type, DebugVariables.evaluationErrorType);
      expect(result?.result, contains('ran longer than'));
    });

    test('fails an evaluation in flight when the isolate resumes', () async {
      final reply = Completer<Response>();
      service.onEvaluate = (frameIndex, expression) => reply.future;

      final pending = variables.evaluate('box');
      variables.clear();
      reply.complete(_object('objects/a'));
      final result = await pending;

      expect(result?.type, DebugVariables.evaluationErrorType);
      expect(result?.result, contains('resumed'));
      expect(result?.variablesReference, isNull);
    });

    test('fails an evaluation when the VM service goes away', () async {
      service.onEvaluate = (frameIndex, expression) async {
        throw RPCError('evaluateInFrame', 112, 'Service has disappeared');
      };

      final result = await variables.evaluate('box');

      expect(result?.result, 'Service has disappeared');
      expect(result?.type, DebugVariables.evaluationErrorType);
    });

    test('answers evaluations sent at once each with its own value', () async {
      final replies = <String, Completer<Response>>{};
      service.onEvaluate = (frameIndex, expression) =>
          (replies[expression] = Completer<Response>()).future;
      for (final name in ['a', 'b', 'c']) {
        service.objects['objects/$name'] = Instance(
          id: 'objects/$name',
          kind: InstanceKind.kPlainInstance,
          fields: [BoundField(name: 'name', value: _string(name))],
        );
      }

      final pending = [
        for (final name in ['a', 'b', 'c']) variables.evaluate(name),
      ];
      for (final name in ['c', 'a', 'b']) {
        replies[name]?.complete(_object('objects/$name'));
      }
      final results = await Future.wait(pending);

      final references = {
        for (final result in results) result?.variablesReference,
      };
      expect(references, hasLength(3));
      final names = [
        for (final result in results)
          (await variables.getVariables(result?.variablesReference ?? 0))
              .single
              .value,
      ];
      expect(names, ['a', 'b', 'c']);
    });

    test('keeps a value whose class is named like an error a value', () async {
      service.onEvaluate = (frameIndex, expression) async => InstanceRef(
            id: 'objects/value',
            kind: InstanceKind.kPlainInstance,
            classRef:
                ClassRef(id: 'classes/LanguageError', name: 'LanguageError'),
          );

      final result = await variables.evaluate('value');

      expect(result?.result, 'Instance of LanguageError');
      expect(result?.type, 'LanguageError');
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

InstanceRef _string(String value) {
  return InstanceRef(
    id: 'objects/string-$value',
    kind: InstanceKind.kString,
    classRef: ClassRef(id: 'classes/String', name: 'String'),
    valueAsString: value,
  );
}

InstanceRef _object(String id, {String? kind}) {
  return InstanceRef(
    id: id,
    kind: kind ?? InstanceKind.kPlainInstance,
    classRef: ClassRef(id: 'classes/Box', name: 'Box'),
  );
}

class _FakeVmService implements VmService {
  Stack stack = Stack(frames: const []);
  final Map<String, Obj> objects = {};
  final List<int?> requestedCounts = [];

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
    requestedCounts.add(count);
    final object = switch (objects[objectId]) {
      Instance(kind: InstanceKind.kString, :final valueAsString?, :final length)
          when count != null && valueAsString.length > count =>
        Instance(
          id: objectId,
          kind: InstanceKind.kString,
          valueAsString: valueAsString.substring(0, count),
          length: length,
          count: count,
        ),
      final other => other,
    };
    if (object == null) {
      throw RPCError('getObject', 113, 'Unknown object');
    }
    return object;
  }

  Future<Response> Function(int frameIndex, String expression) onEvaluate =
      (frameIndex, expression) async => _int(0);

  @override
  Future<Response> evaluateInFrame(
    String isolateId,
    int frameIndex,
    String expression, {
    Map<String, String>? scope,
    bool? disableBreakpoints,
    String? idZoneId,
  }) {
    return onEvaluate(frameIndex, expression);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
