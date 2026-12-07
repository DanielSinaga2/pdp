import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../history/domain/history_repository.dart';
import '../../settings/domain/settings_repository.dart';
import '../domain/photo_repository.dart';
import '../domain/prediction_repository.dart';
import '../domain/rice_photo_screening.dart';
import '../domain/scan_photo.dart';

sealed class ScanEvent {
  const ScanEvent();
}

final class PickPhoto extends ScanEvent {
  const PickPhoto(this.source);

  final PhotoSource source;
}

final class RecoverPickerPhoto extends ScanEvent {
  const RecoverPickerPhoto();
}

final class CapturedPhoto extends ScanEvent {
  const CapturedPhoto(this.bytes);

  final Uint8List bytes;
}

final class AnalyzePhoto extends ScanEvent {
  const AnalyzePhoto({this.confidencePercent = AppSettings.defaultConfidencePercent});

  final int confidencePercent;
}

enum ScanStatus { idle, picking, recovering, ready, analyzing, success, failure }

class ScanState {
  const ScanState(
    this.status, {
    this.photo,
    this.prediction,
    this.errorMessage,
    this.historySaveFailed = false,
  });

  final ScanStatus status;
  final Uint8List? photo;
  final ScanPrediction? prediction;
  final String? errorMessage;
  final bool historySaveFailed;

  bool get isBusy =>
      status == ScanStatus.picking ||
      status == ScanStatus.recovering ||
      status == ScanStatus.analyzing;
}

class ScanBloc extends Bloc<ScanEvent, ScanState> {
  ScanBloc(this._photos, this._scanPhoto, this._history)
    : super(const ScanState(ScanStatus.idle)) {
    on<PickPhoto>(_pickPhoto);
    on<RecoverPickerPhoto>(_recoverPhoto);
    on<CapturedPhoto>((event, emit) {
      if (state.isBusy) return;
      emit(ScanState(ScanStatus.ready, photo: event.bytes));
    });
    on<AnalyzePhoto>(_analyzePhoto);
  }

  final PhotoRepository _photos;
  final ScanPhoto _scanPhoto;
  final HistoryRepository _history;

  Future<void> _pickPhoto(PickPhoto event, Emitter<ScanState> emit) {
    return _loadPhoto(
      emit,
      status: ScanStatus.picking,
      load: () => _photos.pickPhoto(event.source),
      failureMessage: switch (event.source) {
        PhotoSource.camera => 'Kamera gagal mengambil foto. Silakan coba lagi.',
        PhotoSource.gallery => 'Galeri gagal dibuka. Silakan coba lagi.',
      },
    );
  }

  Future<void> _recoverPhoto(
    RecoverPickerPhoto event,
    Emitter<ScanState> emit,
  ) {
    return _loadPhoto(
      emit,
      status: ScanStatus.recovering,
      load: _photos.recoverPhoto,
      failureMessage: 'Foto sebelumnya gagal dipulihkan. Silakan pilih ulang.',
    );
  }

  Future<void> _loadPhoto(
    Emitter<ScanState> emit, {
    required ScanStatus status,
    required Future<Uint8List?> Function() load,
    required String failureMessage,
  }) async {
    if (state.isBusy) return;

    final previous = state;
    emit(ScanState(status, photo: previous.photo));
    try {
      final photo = await load();
      emit(photo == null ? previous : ScanState(ScanStatus.ready, photo: photo));
    } on Exception catch (error) {
      emit(
        ScanState(
          ScanStatus.failure,
          photo: previous.photo,
          errorMessage: error is FormatException
              ? 'Foto tidak dapat dibaca. Coba pilih foto lain.'
              : failureMessage,
        ),
      );
    }
  }

  Future<void> _analyzePhoto(AnalyzePhoto event, Emitter<ScanState> emit) async {
    final photo = state.photo;
    if (photo == null || state.isBusy) return;

    emit(ScanState(ScanStatus.analyzing, photo: photo));
    try {
      final prediction = await _scanPhoto(photo);
      final thresholdPercent = AppSettings.effectiveThreshold(
        event.confidencePercent,
      );
      final threshold = thresholdPercent / 100;
      if (!prediction.confidence.isFinite ||
          prediction.confidence < 0 ||
          prediction.confidence > 1) {
        emit(ScanState(
          ScanStatus.failure,
          photo: photo,
          errorMessage: 'Keluaran model tidak valid. Silakan coba lagi.',
        ));
        return;
      }
      if (!prediction.isSimulated && prediction.confidence < threshold) {
        final score = (prediction.confidence * 100).toStringAsFixed(1)
            .replaceFirst('.', ',');
        emit(ScanState(
          ScanStatus.failure,
          photo: photo,
          errorMessage: 'Hasil belum meyakinkan: confidence $score%, '
              'ambang $thresholdPercent%. Foto tidak disimpan. '
              'Coba foto lebih dekat atau evaluasi ambang di Pengaturan.',
        ));
        return;
      }
      var historySaveFailed = false;
      try {
        await _history.save(
          label: prediction.label,
          confidence: prediction.confidence,
          scannedAt: DateTime.now(),
          isSimulated: prediction.isSimulated,
          photo: photo,
        );
      } catch (_) {
        historySaveFailed = true;
      }

      emit(ScanState(
        ScanStatus.success,
        photo: photo,
        prediction: prediction,
        historySaveFailed: historySaveFailed,
      ));
    } on Exception catch (error) {
      emit(
        ScanState(
          ScanStatus.failure,
          photo: photo,
          errorMessage: switch (error) {
            UnsupportedPrediction(:final modelClass, :final confidence) =>
              'Model memprediksi kondisi di luar cakupan aplikasi: '
              '${modelClass.replaceAll('_', ' ')} '
              '(${(confidence * 100).toStringAsFixed(1)}%). '
              'Diagnosis belum didukung dan foto tidak disimpan.',
            UnsuitableRicePhoto() =>
              'Foto belum bisa dianalisis. Pilih foto daun padi yang terlihat jelas.',
            _ => 'Analisis gagal. Silakan coba lagi.',
          },
        ),
      );
    }
  }
}
