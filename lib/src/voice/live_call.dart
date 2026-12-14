import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '../copilot.dart';

/// A live call through the backend's LiveKit voice agent.
class LiveCall {
  LiveCall({required this.onPartial, required this.onHeard, required this.onError});

  final void Function(String text) onPartial;
  final void Function(String text) onHeard;
  final void Function(String message) onError;

  static const _agentTimeout = Duration(seconds: 10);
  static const _releaseTimeout = Duration(seconds: 4);
  static bool _initialized = false;

  final _room = Room();
  EventsListener<RoomEvent>? _events;
  bool _closed = false;
  Completer<void>? _speech;
  String? _speaking;
  Completer<String?>? _released;

  Future<bool> open() async {
    try {
      if (!_initialized) {
        await LiveKitClient.initialize();
        _initialized = true;
      }
      // The last call released the session (manual mode): LiveKit runs it again.
      await AudioManager.instance.setAudioSessionManagementMode(AudioSessionManagementMode.automatic);
      final pass = (await Dio(BaseOptions(connectTimeout: const Duration(seconds: 8)))
              .post<Map<String, dynamic>>('${MusoCopilot.serverUrl}/v1/live',
                  options: Options(headers: MusoCopilot.headers)))
          .data!;
      _listen('partial', onPartial);
      _listen('heard', onHeard);
      _listen('error', onError);
      _listen('said', (id) {
        if (id == _speaking) _finish();
      });
      _listen('released', (text) {
        _released?.complete(text);
        _released = null;
      });
      final agent = Completer<void>();
      _events = _room.createListener()
        ..on<ParticipantConnectedEvent>((_) => agent.isCompleted ? null : agent.complete())
        ..on<RoomDisconnectedEvent>((_) {
          if (!_closed) onError('The live call dropped.');
        });
      await _room.connect(pass['url'] as String, pass['token'] as String);
      if (_room.remoteParticipants.isNotEmpty && !agent.isCompleted) agent.complete();
      await agent.future.timeout(_agentTimeout);
       await _room.localParticipant!.setMicrophoneEnabled(true, audioCaptureOptions: const AudioCaptureOptions(highPassFilter: true));
      await AudioManager.instance.setSpeakerOutputPreferred(true);
      return true;
    } catch (e) {
      debugPrint('COPILOT live: could not start ${e.runtimeType}');
      await close();
      return false;
    }
  }

  /// Speaks [text]; completes when it has played, was hushed, or took clearly longer
  /// than speaking it should (about 15 characters a second).
  Future<void> say(String text) async {
    _finish();
    final speech = _speech = Completer<void>();
    final sent = await _send('say', text);
    if (identical(speech, _speech)) _speaking = sent;
    return speech.future.timeout(Duration(milliseconds: 4000 + 90 * text.length), onTimeout: hush);
  }

  /// Stops the copilot's voice at once.
  Future<void> hush() async {
    if (_speech == null) return;
    debugPrint('COPILOT live: hushed');
    _finish();
    await _send('hush', '-');
  }

  /// Hold to talk starts: drops anything heard but not yet sent.
  Future<void> hold() => _send('hold', '-');

  /// Hold to talk ends: the agent ends the turn now; returns its last words, or null
  /// when the agent did not answer in time.
  Future<String?> release() async {
    _released?.complete(null);
    final released = _released = Completer<String?>();
    await _send('release', '-');
    return released.future.timeout(_releaseTimeout, onTimeout: () => null);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _finish();
    _released?.complete(null);
    _released = null;
    await _events?.dispose();
    await _room.disconnect();
    await _room.dispose();
    // Disconnecting alone left iOS recording (the mic dot stayed on). Muting the mic before
    // it instead left the next call silent; releasing the session does neither.
    try {
      await AudioManager.instance.deactivateAudioSession();
    } catch (_) {}
  }

  void _listen(String topic, void Function(String text) handler) {
    _room.registerTextStreamHandler(topic, (TextStreamReader reader, String _) async {
      handler(await reader.readAll());
    });
  }

  /// Not `sendText`: it declares the size in UTF-16 units, so the agent rejects any
  /// text with a character outside ASCII (₹, –, Hindi).
  Future<String?> _send(String topic, String text) async {
    try {
      final writer = await _room.localParticipant?.streamText(StreamTextOptions(topic: topic, totalSize: utf8.encode(text).length));
      if (writer == null) return null;
      await writer.write(text);
      await writer.close();
      return writer.info.id;
    } catch (e) {
      debugPrint('COPILOT live: send failed ${e.runtimeType}');
      return null;
    }
  }

  void _finish() {
    _speech?.complete();
    _speech = null;
    _speaking = null;
  }
}
