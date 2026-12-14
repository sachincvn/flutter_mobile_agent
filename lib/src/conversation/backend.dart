import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../copilot.dart';

/// The backend's answer to one turn, or why there is none.
typedef TurnResult = ({Map<String, dynamic>? reply, String? problem});

/// Talks to the copilot backend over HTTP.
class Backend {
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 40)));

  static const _retryAfter = Duration(seconds: 1);
  static const _healthTimeout = Duration(seconds: 4);

  /// Sends one turn. A request that never reached the server is sent once more; one
  /// that timed out waiting for the answer is not, since the server may have acted.
  /// With [onSay] the reply streams: its words arrive as they are written.
  Future<TurnResult> turn(Map<String, Object?> body, {void Function(String words)? onSay}) async {
    for (var attempt = 0;; attempt++) {
      try {
        final watch = Stopwatch()..start();
        if (onSay != null) return await _streamed(body, onSay, watch);
        final res = await dio.post<Map<String, dynamic>>(
          '${MusoCopilot.serverUrl}/v1/turn',
          options: Options(headers: MusoCopilot.headers),
          data: body,
        );
        debugPrint('COPILOT timing: ${timing(watch.elapsedMilliseconds, res.headers.value('server-timing'))}');
        return (reply: res.data, problem: null);
      } on DioException catch (e) {
        debugPrint('COPILOT turn failed ${e.response?.statusCode} ${e.message}');
        if (attempt == 0 && _unreachable(e)) {
          await Future<void>.delayed(_retryAfter);
          continue;
        }
        return (reply: null, problem: _problem(e));
      }
    }
  }

  Future<TurnResult> _streamed(Map<String, Object?> body, void Function(String) onSay, Stopwatch watch) async {
    final res = await dio.post<ResponseBody>(
      '${MusoCopilot.serverUrl}/v1/turn',
      options: Options(headers: MusoCopilot.headers, responseType: ResponseType.stream),
      data: {...body, 'stream': true},
    );
    final lines = res.data!.stream.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data: ')) continue;
      final event = jsonDecode(line.substring(6)) as Map<String, dynamic>;
      if (event['say'] case final String words) {
        onSay(words);
      } else if (event['reply'] case final Map<String, dynamic> reply) {
        debugPrint('COPILOT timing: ${timing(watch.elapsedMilliseconds, event['timing'] as String?)}');
        return (reply: reply, problem: null);
      } else if (event['error'] != null) {
        debugPrint('COPILOT turn failed ${event['error']}');
        return (reply: null, problem: _byStatus(event['error'] as int?));
      }
    }
    return (reply: null, problem: offline);
  }

  /// Whether the server answers at all.
  Future<bool> reachable() async {
    try {
      await dio.get<Object?>('${MusoCopilot.serverUrl}/health',
          options: Options(sendTimeout: _healthTimeout, receiveTimeout: _healthTimeout));
      return true;
    } on DioException catch (e) {
      return !_unreachable(e) && e.type != DioExceptionType.receiveTimeout;
    }
  }

  /// Names the address it tried, so a wrong address or network is easy to spot.
  static String get offline =>
      "Can't reach the copilot server (${Uri.tryParse(MusoCopilot.serverUrl)?.authority ?? MusoCopilot.serverUrl}). "
      'Check it is running and the phone is on the same network.';

  static String _problem(DioException e) => _byStatus(e.response?.statusCode);

  static String _byStatus(int? status) => switch (status) {
        401 => 'Access token rejected.',
        403 => 'The AI key was rejected.',
        402 => "The copilot's spending cap is used up.",
        _ => offline,
      };

  static bool _unreachable(DioException e) =>
      e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout;
}

@visibleForTesting
String timing(int roundTripMs, String? header) {
  int? dur(String name) => int.tryParse(RegExp('$name;dur=(\\d+)').firstMatch(header ?? '')?.group(1) ?? '');
  final server = dur('total');
  final claude = dur('claude');
  final calls = RegExp(r'(\d+) calls').firstMatch(header ?? '')?.group(1);
  String s(int ms) => '${(ms / 1000).toStringAsFixed(1)}s';
  if (server == null) return 'turn ${s(roundTripMs)}';
  return 'turn ${s(roundTripMs)} = server ${s(server)} (claude ${s(claude ?? 0)}, ${calls ?? '?'} calls) '
      '+ network ${s(roundTripMs - server)}';
}
