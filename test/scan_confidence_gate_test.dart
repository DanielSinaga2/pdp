import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdp/features/history/domain/history_repository.dart';
import 'package:pdp/features/knowledge/domain/condition_label.dart';
import 'package:pdp/features/scan/domain/photo_repository.dart';
import 'package:pdp/features/scan/domain/prediction_repository.dart';
import 'package:pdp/features/scan/domain/rice_photo_screening.dart';
import 'package:pdp/features/scan/domain/scan_photo.dart';
import 'package:pdp/features/scan/presentation/scan_bloc.dart';

void main() {
  for (final scenario in [
    (score: 0.65, threshold: 60, accepted: true),
    (score: 0.65, threshold: 75, accepted: false),
    (score: 0.284, threshold: 0, accepted: false),
    (score: 0.50, threshold: 50, accepted: true),
    (score: 0.49, threshold: 50, accepted: false),
  ]) {
    test('confidence ${scenario.score}, threshold ${scenario.threshold}', () async {
      final history = _History();
      final bloc = ScanBloc(
        _Photos(), ScanPhoto(_Prediction(scenario.score), _Screening()), history,
      );
      addTearDown(bloc.close);
      final ready = bloc.stream.firstWhere((state) => state.status == ScanStatus.ready);
      bloc.add(CapturedPhoto(Uint8List.fromList([1])));
      await ready;
      final done = bloc.stream.firstWhere((state) =>
          state.status == ScanStatus.success || state.status == ScanStatus.failure);
      bloc.add(AnalyzePhoto(confidencePercent: scenario.threshold));
      final state = await done;
      expect(state.status, scenario.accepted ? ScanStatus.success : ScanStatus.failure);
      expect(history.saves, scenario.accepted ? 1 : 0);
      if (!scenario.accepted) {
        expect(state.errorMessage, contains('confidence'));
        expect(state.errorMessage, contains('ambang'));
      }
    });
  }
}

class _Photos implements PhotoRepository {
  @override
  Future<Uint8List?> pickPhoto(PhotoSource source) async => null;
  @override
  Future<Uint8List?> recoverPhoto() async => null;
}
class _Screening implements RicePhotoScreening {
  @override
  Future<bool> accepts(Uint8List photo) async => true;
}
class _Prediction implements PredictionRepository {
  _Prediction(this.score);
  final double score;
  @override
  Future<ScanPrediction> predict(Uint8List photo) async =>
      ScanPrediction(label: ConditionLabel.blast, confidence: score, isSimulated: false);
}
class _History implements HistoryRepository {
  int saves = 0;
  @override
  Future<void> save({
    required ConditionLabel label,
    required double confidence,
    required DateTime scannedAt,
    required bool isSimulated,
    required Uint8List photo,
  }) async { saves++; }
  @override
  Future<List<HistoryEntry>> list({ConditionLabel? label}) async => [];
  @override
  Future<Uint8List?> readPhoto(int id) async => null;
  @override
  Future<void> delete(int id) async {}
}
