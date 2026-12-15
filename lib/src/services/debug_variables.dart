import 'package:lumide_api/lumide_api.dart';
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
  })  : _service = service,
        _isolateId = isolateId,
        _logError = logError;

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
  }

  int _addReference(_VariablesReference reference) {
    final id = _nextReference++;
    _references[id] = reference;
    return id;
  }

  Future<List<LumideDebugStackFrame>> getStackFrames() async {
    final service = _service();
    final isolateId = _isolateId();
    if (service == null || isolateId == null) return const [];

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
    if (frame == null) return const [];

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
      result.add(
        await _buildDebugVariable(
          name: variable.name ?? '<unnamed>',
          value: variable.value,
          isolateId: isolateId,
          evaluateName: variable.name,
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
      if (object is! Instance) return const [];

      final result = <LumideDebugVariable>[];

      for (final field in object.fields ?? const <BoundField>[]) {
        final fieldName =
            field.name?.toString() ?? field.decl?.name ?? '<field>';
        result.add(
          await _buildDebugVariable(
            name: fieldName,
            value: field.value,
            isolateId: isolateId,
            evaluateName: _fieldEvaluateName(parentEvaluateName, field.name),
          ),
        );
      }

      final elements = object.elements ?? const <dynamic>[];
      for (int index = 0; index < elements.length; index++) {
        result.add(
          await _buildDebugVariable(
            name: '[$index]',
            value: elements[index],
            isolateId: isolateId,
            evaluateName: parentEvaluateName == null
                ? null
                : '$parentEvaluateName[$index]',
          ),
        );
      }

      for (final association
          in object.associations ?? const <MapAssociation>[]) {
        final keyLabel = await _debugValueToString(association.key, isolateId);
        result.add(
          await _buildDebugVariable(
            name: '[${keyLabel.isEmpty ? '<key>' : keyLabel}]',
            value: association.value,
            isolateId: isolateId,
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

  String? _fieldEvaluateName(String? parentEvaluateName, dynamic fieldName) {
    if (parentEvaluateName == null) return null;
    return switch (fieldName) {
      final String name when _isValidDartIdentifier(name) =>
        '$parentEvaluateName.$name',
      _ => null,
    };
  }

  static final _dartIdentifierRegex = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  bool _isValidDartIdentifier(String value) {
    return _dartIdentifierRegex.hasMatch(value);
  }

  Future<String?> _getSafeDebugStringValue(
    InstanceRef ref,
    String? isolateId,
  ) async {
    if (ref.kind == InstanceKind.kNull) return 'null';

    if (ref.valueAsStringIsTruncated == true &&
        ref.id != null &&
        isolateId != null) {
      try {
        final obj = await _service()?.getObject(isolateId, ref.id!);
        if (obj is Instance && obj.valueAsString != null) {
          return obj.valueAsString;
        }
      } catch (_) {}
    }

    if (ref.valueAsString case final value?) return value;
    return null;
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
    if (service == null || isolateId == null) return null;

    try {
      final resolvedFrameId = frameId ?? 0;
      final response = await service.evaluateInFrame(
        isolateId,
        resolvedFrameId,
        expression,
        disableBreakpoints: true,
      );

      return switch (response) {
        InstanceRef instanceRef => LumideDebugEvaluationResult(
            result: await _debugValueToString(instanceRef, isolateId),
            type: instanceRef.classRef?.name,
          ),
        ErrorRef errorRef => LumideDebugEvaluationResult(
            result: errorRef.message ?? 'Evaluation failed',
            type: errorRef.kind,
          ),
        _ => LumideDebugEvaluationResult(result: response.toString()),
      };
    } catch (e) {
      return LumideDebugEvaluationResult(
        result: 'Evaluation failed: $e',
        type: 'error',
      );
    }
  }
}
