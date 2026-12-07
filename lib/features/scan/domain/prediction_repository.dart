import 'dart:typed_data';

import '../../knowledge/domain/condition_label.dart';

/// The most likely model class is not supported by the diagnosis rules.
class UnsupportedPrediction implements Exception {
  const UnsupportedPrediction(this.modelClass, this.confidence);
  final String modelClass;
  final double confidence;

  @override
  String toString() => 'UnsupportedPrediction($modelClass, $confidence)';
}

class ScanPrediction {
  const ScanPrediction({
    required this.label,
    required this.confidence,
    required this.isSimulated,
  });

  final ConditionLabel label;
  final double confidence;
  final bool isSimulated;
}

abstract interface class PredictionRepository {
  /// Returns an on-device prediction with confidence between 0 and 1.
  /// Implementations surface model and preprocessing errors by throwing.
  Future<ScanPrediction> predict(Uint8List photo);
}
