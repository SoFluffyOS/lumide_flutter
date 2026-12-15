import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_flutter/src/services/debug_evaluate_names.dart';
import 'package:path/path.dart' as path;
import 'package:vm_service/vm_service.dart';

/// What a variables reference handed to Lumide stands for.
sealed class _VariablesReference {
  const _VariablesReference();
}

/// A frame's locals.
final class _ScopeReference extends _VariablesReference {
  const _ScopeReference({required this.variables, required this.isolateId});

  final List<BoundVariable> variables;
  final String? isolateId;
}

/// The children of a value, such as an object's fields.
final class _ValueReference extends _VariablesReference {
  const _ValueReference({
    required this.value,
    required this.isolateId,
    this.evaluateName,
  });

  final dynamic value;
  final String? isolateId;
  final String? evaluateName;
}

/// The stack frames, variables and evaluations of the paused isolate the
/// debugger shows.
///
/// Scopes and expandable values share one series of variables references
/// that only grows for the life of this object, so a reference from an
/// earlier stop, or a late reply to one, never names something else.
class DebugVariables {
  DebugVariables({
    required VmService? Function() service,
    required String? Function() isolateId,
    required Future<void> Function(String message, [Object? error]) logError,
    Duration evaluationTimeout = defaultEvaluationTimeout,
  })  : _service = service,
        _isolateId = isolateId,
        _logError = logError,
        _evaluationTimeout = evaluationTimeout;

  /// How long an expression may run before its evaluation fails.
  static const defaultEvaluationTimeout = Duration(seconds: 10);

  final Duration _evaluationTimeout;

  /// Completes when the current stop ends, failing the evaluations still
  /// waiting for the VM.
  Completer<void> _stopEnded = Completer<void>();

  final VmService? Function() _service;
  final String? Function() _isolateId;
  final Future<void> Function(String message, [Object? error]) _logError;

  final Map<int, Frame> _framesById = {};
  final Map<int, int> _scopeReferenceByFrameId = {};
  final Map<int, _VariablesReference> _references = {};
  int _nextReference = 1;

  /// Forgets the frames and variables of the last stop, when the isolate
  /// resumes, stops again or goes away. The references handed out so far
  /// answer nothing from then on.
  void clear() {
    _framesById.clear();
    _scopeReferenceByFrameId.clear();
    _references.clear();

    final ended = _stopEnded;
    _stopEnded = Completer<void>();
    ended.complete();
  }

  int _addReference(_VariablesReference reference) {
    final id = _nextReference++;
    _references[id] = reference;
    return id;
  }

  Future<List<LumideDebugStackFrame>> getStackFrames() async {
    final service = _service();
    final isolateId = _isolateId();
    if (service == null || isolateId == null) {
      return const [];
    }

    try {
      final stack = await service.getStack(isolateId);
      final frames = stack.frames ?? const <Frame>[];
      _framesById.clear();
      _scopeReferenceByFrameId.clear();

      final result = <LumideDebugStackFrame>[];
      for (int index = 0; index < frames.length; index++) {
        final frame = frames[index];
        final location = frame.location;
        final sourceUri = location?.script?.uri;
        final line = location?.line;

        if (sourceUri == null || sourceUri.isEmpty || line == null) {
          continue;
        }

        final frameId = frame.index ?? index;
        _framesById[frameId] = frame;

        result.add(
          LumideDebugStackFrame(
            id: frameId,
            name: frame.function?.name ?? '<frame>',
            sourceUri: sourceUri,
            sourceName: path.basename(Uri.parse(sourceUri).path),
            line: line,
            column: location?.column ?? 1,
            endLine: location?.line,
            endColumn: location?.column,
          ),
        );
      }

      return result;
    } catch (e) {
      await _logError('Failed to load stack frames', e);
      return const [];
    }
  }

  Future<List<LumideDebugScope>> getScopes(int frameId) async {
    final frame = _framesById[frameId];
    if (frame == null) {
      return const [];
    }

    final variables = frame.vars ?? const <BoundVariable>[];
    final scopeReference = _scopeReferenceByFrameId[frameId] ??= _addReference(
      _ScopeReference(variables: variables, isolateId: _isolateId()),
    );

    return [
      LumideDebugScope(
        id: scopeReference,
        name: 'Locals',
        presentationHint: 'locals',
        namedVariables: variables.length,
      ),
    ];
  }

  Future<List<LumideDebugVariable>> getVariables(int variablesReference) async {
    return switch (_references[variablesReference]) {
      _ScopeReference(:final variables, :final isolateId) =>
        _buildDebugVariablesFromBoundVariables(variables, isolateId),
      final _ValueReference reference => _buildChildVariables(reference),
      null => Future.value(const <LumideDebugVariable>[]),
    };
  }

  Future<List<LumideDebugVariable>> _buildDebugVariablesFromBoundVariables(
    List<BoundVariable> variables,
    String? isolateId,
  ) async {
    final result = <LumideDebugVariable>[];
    for (final variable in variables) {
      final name = variable.name;
      result.add(
        await _buildDebugVariable(
          name: name ?? '<unnamed>',
          value: variable.value,
          isolateId: isolateId,
          evaluateName: switch (name) {
            final local? when isDartIdentifier(local) => local,
            _ => null,
          },
        ),
      );
    }
    return result;
  }

  Future<List<LumideDebugVariable>> _buildChildVariables(
    _ValueReference entry,
  ) async {
    if (entry.value case final InstanceRef instanceRef) {
      return _buildInstanceChildVariables(
        instanceRef,
        isolateId: entry.isolateId,
        parentEvaluateName: entry.evaluateName,
      );
    }

    return const <LumideDebugVariable>[];
  }

  Future<List<LumideDebugVariable>> _buildInstanceChildVariables(
    InstanceRef instanceRef, {
    required String? isolateId,
    String? parentEvaluateName,
  }) async {
    final service = _service();
    final objectId = instanceRef.id;
    if (service == null || isolateId == null || objectId == null) {
      return const [];
    }

    try {
      final object = await service.getObject(isolateId, objectId);
      if (object is! Instance) {
        return const [];
      }

      final result = <LumideDebugVariable>[];

      for (final field in object.fields ?? const <BoundField>[]) {
        final accessName = fieldAccessName(field);
        result.add(
          await _buildDebugVariable(
            name: accessName ?? '<field>',
            value: field.value,
            isolateId: isolateId,
            evaluateName: memberEvaluateName(parentEvaluateName, accessName),
          ),
        );
      }

      final isSet = object.kind == InstanceKind.kSet;
      final elements = object.elements ?? const <dynamic>[];
      for (int index = 0; index < elements.length; index++) {
        result.add(
          await _buildDebugVariable(
            name: '[$index]',
            value: elements[index],
            isolateId: isolateId,
            evaluateName: elementEvaluateName(
              parentEvaluateName,
              index,
              isSet: isSet,
            ),
          ),
        );
      }

      for (final association
          in object.associations ?? const <MapAssociation>[]) {
        final key = association.key;
        final keyLabel =
            mapKeyLiteral(key) ?? await _debugValueToString(key, isolateId);
        result.add(
          await _buildDebugVariable(
            name: switch (keyLabel.isEmpty) {
              true => '[<key>]',
              false => '[$keyLabel]',
            },
            value: association.value,
            isolateId: isolateId,
            evaluateName: mapEntryEvaluateName(parentEvaluateName, key),
          ),
        );
      }

      return result;
    } catch (e) {
      await _logError('Failed to load child debug variables', e);
      return const [];
    }
  }

  Future<LumideDebugVariable> _buildDebugVariable({
    required String name,
    required dynamic value,
    required String? isolateId,
    String? evaluateName,
  }) async {
    return LumideDebugVariable(
      name: name,
      value: await _debugValueToString(value, isolateId),
      type: _debugTypeFor(value),
      evaluateName: evaluateName,
      variablesReference: _createVariablesReference(
        value,
        isolateId,
        evaluateName: evaluateName,
      ),
    );
  }

  String? _debugTypeFor(dynamic value) {
    return switch (value) {
      InstanceRef(:final classRef?) => classRef.name,
      TypeArgumentsRef(:final name?) => name,
      Sentinel(:final kind?) => kind,
      _ => null,
    };
  }

  int? _createVariablesReference(
    dynamic value,
    String? isolateId, {
    String? evaluateName,
  }) {
    if (!_isExpandableDebugValue(value) || isolateId == null) {
      return null;
    }

    return _addReference(
      _ValueReference(
        value: value,
        isolateId: isolateId,
        evaluateName: evaluateName,
      ),
    );
  }

  bool _isExpandableDebugValue(dynamic value) {
    return switch (value) {
      InstanceRef() => switch (value.kind) {
          InstanceKind.kPlainInstance ||
          InstanceKind.kRecord ||
          InstanceKind.kList ||
          InstanceKind.kSet ||
          InstanceKind.kMap =>
            true,
          _ => false,
        },
      _ => false,
    };
  }

  /// The most characters of a string value sent to Lumide, so a huge
  /// string doesn't travel at every stop.
  static const maxDisplayedStringLength = 10000;

  Future<String?> _getSafeDebugStringValue(
    InstanceRef ref,
    String? isolateId,
  ) async {
    if (ref.kind == InstanceKind.kNull) {
      return 'null';
    }

    final preview = ref.valueAsString;
    if (ref.valueAsStringIsTruncated != true) {
      return preview;
    }

    final longer = await _stringPrefix(ref, isolateId);
    final shown = longer?.valueAsString ?? preview ?? '';
    final length = longer?.length ?? ref.length;
    if (length != null && shown.length >= length) {
      return shown;
    }

    return switch (length) {
      final fullLength? => '$shown… ($fullLength characters)',
      null => '$shown…',
    };
  }

  /// The first [maxDisplayedStringLength] characters of the string [ref]
  /// points to, of which the VM sent only a preview.
  Future<Instance?> _stringPrefix(InstanceRef ref, String? isolateId) async {
    final service = _service();
    final objectId = ref.id;
    if (service == null || objectId == null || isolateId == null) {
      return null;
    }

    try {
      final object = await service.getObject(
        isolateId,
        objectId,
        count: maxDisplayedStringLength,
      );
      return switch (object) {
        final Instance instance when instance.valueAsString != null => instance,
        _ => null,
      };
    } catch (_) {
      return null;
    }
  }

  Future<String> _debugValueToString(dynamic value, String? isolateId) async {
    return switch (value) {
      null => 'null',
      InstanceRef instanceRef => await _getSafeDebugStringValue(
              instanceRef, isolateId) ??
          'Instance of ${instanceRef.classRef?.name ?? instanceRef.kind ?? 'object'}',
      TypeArgumentsRef(:final name?) when name.isNotEmpty => name,
      TypeArgumentsRef() => '<type arguments>',
      Sentinel(:final valueAsString?) when valueAsString.isNotEmpty =>
        valueAsString,
      Sentinel(:final kind?) when kind.isNotEmpty => '<$kind>',
      ObjRef(:final id?) => 'Object $id',
      _ => value.toString(),
    };
  }

  Future<LumideDebugEvaluationResult?> evaluate(
    String expression, {
    int? frameId,
  }) async {
    final service = _service();
    final isolateId = _isolateId();
    if (service == null || isolateId == null) {
      return null;
    }

    final stopEnded = _stopEnded;
    final evaluation = service.evaluateInFrame(
      isolateId,
      frameId ?? 0,
      expression,
      disableBreakpoints: true,
    );

    try {
      final response = await Future.any<Response?>([
        evaluation,
        stopEnded.future.then((_) => null),
      ]).timeout(_evaluationTimeout);
      if (response == null) {
        return _resumedError;
      }

      final result = switch (response) {
        InstanceRef instanceRef => LumideDebugEvaluationResult(
            result: await _debugValueToString(instanceRef, isolateId),
            type: instanceRef.classRef?.name,
            variablesReference: _createVariablesReference(
              instanceRef,
              isolateId,
              evaluateName: expression,
            ),
          ),
        ErrorRef errorRef => evaluationError(_errorRefMessage(errorRef)),
        Sentinel(:final valueAsString?) => evaluationError(valueAsString),
        _ => evaluationError('The expression gave no value'),
      };
      if (stopEnded.isCompleted) {
        return _resumedError;
      }

      return result;
    } on TimeoutException {
      final seconds = _evaluationTimeout.inSeconds;
      return evaluationError('The expression ran longer than $seconds seconds');
    } on RPCError catch (error) {
      return evaluationError(_rpcErrorMessage(error));
    } catch (error) {
      return evaluationError('$error');
    }
  }

  /// The type of every failed evaluation's result, whose text is then the
  /// reason it failed. A value's type is its class name.
  static const evaluationErrorType = 'error';

  static final _resumedError = evaluationError(
    'The program resumed before the expression finished',
  );

  /// A failed evaluation that shows [message].
  static LumideDebugEvaluationResult evaluationError(String message) {
    return LumideDebugEvaluationResult(
      result: message,
      type: evaluationErrorType,
    );
  }

  static final _syntheticCompilerError = RegExp(
    r'^org-dartlang-debug:synthetic_debug_expression:\d+:\d+: Error: (.*)$',
    multiLine: true,
  );
  static final _stackTraceLine = RegExp(r'^#\d+\s');

  /// The compiler's own messages, such as "Undefined name 'foo'.", without
  /// the location in the file it compiles the expression in.
  static String? _compilerMessages(String? output) {
    if (output == null) {
      return null;
    }

    final messages = [
      for (final match in _syntheticCompilerError.allMatches(output))
        if (match.group(1) case final message?) message.trim(),
    ];
    if (messages.isNotEmpty) {
      return messages.join('\n');
    }

    final trimmed = output.trim();
    return switch (trimmed.isEmpty) {
      true => null,
      false => trimmed,
    };
  }

  String _rpcErrorMessage(RPCError error) {
    final isCompilationError =
        error.code == RPCErrorKind.kExpressionCompilationError.code;
    if (!isCompilationError) {
      return error.message;
    }

    return _compilerMessages(error.details) ?? error.message;
  }

  /// What an expression that threw threw, without the VM's "Unhandled
  /// exception:" heading and stack trace.
  String _errorRefMessage(ErrorRef error) {
    final message = error.message;
    if (message == null || message.trim().isEmpty) {
      return 'Evaluation failed';
    }

    return switch (error.kind) {
      ErrorKind.kUnhandledException => _exceptionText(message),
      ErrorKind.kLanguageError => _compilerMessages(message) ?? message,
      _ => message.trim(),
    };
  }

  String _exceptionText(String message) {
    final lines = message.split('\n');
    final start = switch (lines.first.trim() == 'Unhandled exception:') {
      true => 1,
      false => 0,
    };

    final exceptionLines = lines
        .skip(start)
        .takeWhile((line) => !_stackTraceLine.hasMatch(line))
        .join('\n')
        .trim();
    return switch (exceptionLines.isEmpty) {
      true => message.trim(),
      false => exceptionLines,
    };
  }
}
