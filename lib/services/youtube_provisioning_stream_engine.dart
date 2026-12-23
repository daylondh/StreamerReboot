import '../domain/stream_session.dart';
import 'app_log.dart';
import 'stream_engine.dart';
import 'youtube_live_service.dart';

/// Couples local recording to YouTube broadcast and ingest-stream creation.
class YouTubeProvisioningStreamEngine implements StreamEngine {
  YouTubeProvisioningStreamEngine({
    required this.localRecording,
    required this.youtube,
    this.report,
  });

  final StreamEngine localRecording;
  final YouTubeLiveService youtube;
  final StreamDiagnosticReport? report;

  @override
  Future<void> start(StreamSession session) async {
    report?.start();
    logMessage(
      '[Stream] Starting capture=${session.captureResolution.name} '
      'output=${session.outputResolution.name} fps=${session.frameRate.value} '
      'bitrateKbps=${session.videoBitrate.kbps} '
      'encoderPreference=${session.encoderPreference.name} '
      'localRecording=${session.recordLocally}',
    );
    try {
      await _startBroadcast(session);
      logMessage('[Stream] Live');
    } catch (error) {
      logMessage('[Stream] Start failed: $error');
      report?.finish('start failed');
      rethrow;
    }
  }

  Future<void> _startBroadcast(StreamSession session) async {
    if (!youtube.isConnected) {
      throw StateError('Connect a YouTube channel before going live.');
    }
    await youtube.prepareBroadcast(session);
    while (true) {
      try {
        await localRecording.start(session);
        if (localRecording case StreamProcessMonitor monitor) {
          final outcome = await Future.any<Object?>([
            youtube.startBroadcast(),
            monitor.processExitCode.then<Object?>((exitCode) {
              return StateError(
                'FFmpeg exited with code $exitCode before YouTube received '
                'video: ${monitor.diagnosticSummary}',
              );
            }),
          ]);
          if (outcome case final Object error) {
            youtube.reportPublisherError(error);
            throw error;
          }
        } else {
          await youtube.startBroadcast();
        }
        if (localRecording case StartupSlateController slateController) {
          await slateController.finishStartupSlate();
        }
        return;
      } catch (error, stackTrace) {
        logMessage('[Stream startup] $error');
        youtube.cancelPendingStart();
        try {
          await localRecording.stop(session);
        } catch (_) {
          // Preserve the failure which caused this attempt to abort.
        }
        if (youtube.useFallbackIngestion()) {
          continue;
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
    }
  }

  @override
  Future<void> switchCamera(String cameraName) =>
      localRecording.switchCamera(cameraName);

  @override
  Future<void> stop(StreamSession session) async {
    logMessage('[Stream] Stop requested');
    Object? recordingError;
    try {
      await localRecording.stop(session);
    } catch (error) {
      recordingError = error;
    }

    Object? youtubeError;
    try {
      await youtube.finishBroadcast();
    } catch (error) {
      youtubeError = error;
    }

    if (recordingError != null) {
      logMessage('[Stream] Publisher cleanup failed: $recordingError');
    }
    if (youtubeError != null) {
      logMessage('[Stream] YouTube finalization failed: $youtubeError');
    }
    report?.finish(
      recordingError == null && youtubeError == null
          ? 'completed'
          : 'stop failed',
    );
    if (recordingError != null) throw recordingError;
    if (youtubeError != null) throw youtubeError;
  }
}
