import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../actions/executor.dart';
import '../core/pointer.dart';
import '../screen/reader.dart';
import '../screen/snapshot.dart';
import '../voice/live_call.dart';
import '../voice/phone_speech.dart';
import 'backend.dart';
import 'echo.dart';

enum SessionState { idle, listening, thinking, speaking }

class ChatMessage {
  const ChatMessage(this.fromUser, this.text);
  final bool fromUser;
  final String text;
}

/// One conversation: hear or read the user, send it with the screen to the backend,
/// act on the reply, say it, and listen again.
class CopilotSession extends ChangeNotifier {
  CopilotSession._();
  static final CopilotSession instance = CopilotSession._();

  /// Follow-up steps the copilot may take on its own after one message.
  static int maxSteps = 6;

  /// While waiting for the user to do a step by hand: how often and how long to watch.
  static Duration watchEvery = const Duration(seconds: 1);
  static Duration watchFor = const Duration(minutes: 3);

  /// Use a live call for voice (falls back to the phone's speech engines).
  static bool live = true;

  /// A live call ends after this long with nobody talking.
  static Duration liveQuiet = const Duration(seconds: 30);

  static const _echoWindow = Duration(seconds: 3);
  static const _lastWords = Duration(milliseconds: 600);
  static const _reconnectEvery = Duration(seconds: 30);

  final _backend = Backend();
  final _phone = PhoneSpeech();

  @visibleForTesting
  Dio get dio => _backend.dio;

  SessionState state = SessionState.idle;
  int _task = 0;
  bool _working = false;

  /// The user's last message and the copilot's latest reply.
  final List<ChatMessage> history = [];

  /// What the user is saying, live.
  String caption = '';
  String? problem;

  /// The copilot asked the user to do a step by hand and is watching the screen.
  bool waiting = false;

  /// The user is talking, not typing: answers show beside the launcher, not in the panel.
  bool get onCall => _byVoice && state != SessionState.idle;

  /// The last request was spoken, not typed: its answer is not a reason to open the panel.
  bool get byVoice => _byVoice;

  /// The live call is still connecting: the mic is not on yet.
  bool get connecting => _opening != null;

  String _sessionId = '';
  bool _byVoice = false;
  int _silences = 0;
  bool _heard = false;
  Timer? _watch;
  LiveCall? _live;
  Future<bool>? _opening;
  int _liveGeneration = 0;
  Timer? _quiet;
  String _lastSaid = '';
  DateTime _saidAt = DateTime(0);
  DateTime _reconnectedAt = DateTime(0);
  Future<void> _speech = Future.value();
  int _talkedOver = 0;
  bool _holding = false;
  bool _oneShot = false;
  String _heldWords = '';
  String _partial = '';

  Future<void> toggle() async {
    switch (state) {
      case SessionState.idle:
        await start();
      case SessionState.speaking:
        await _live?.hush();
        await _phone.stopSpeaking();
        await _listen();
      case SessionState.listening:
      case SessionState.thinking:
        await stop();
    }
  }

  /// A typed message: same conversation, reply shown, not spoken.
  Future<void> send(String text) async {
    text = text.trim();
    if (text.isEmpty) return;
    _stopWaiting();
    await _endLive();
    await _phone.cancelListening();
    await _phone.stopSpeaking();
    problem = null;
    _byVoice = false;
    _oneShot = false;
    _ensureSession();
    await _turn(text);
  }

  Future<void> start() async {
    _oneShot = false;
    _supersede();
    _stopWaiting();
    problem = null;
    _byVoice = true;
    _ensureSession();
    final task = _task;
    _set(SessionState.listening);
    if (live && await _openLive()) return _listen();
    if (task != _task) return;
    final ready = await _phone.prepare(onStatus: _onPhoneStatus, onError: (e) => _log('stt error $e'));
    if (!ready) return _fail('Speech recognition is not available or the microphone was not allowed.');
    _silences = 0;
    await _listen();
  }

  /// Stops listening, speaking and the task under way.
  Future<void> stop() async {
    _supersede();
    _holding = false;
    await _endLive();
    await _phone.cancelListening();
    await _phone.stopSpeaking();
    _set(SessionState.idle);
  }

  /// Hold to talk: listens while the launcher is held, through the live call when there
  /// is one (its voice answers), else the phone's own engine.
  Future<void> holdStart() async {
    _supersede();
    _stopWaiting();
    await _live?.hush();
    await _phone.stopSpeaking();
    problem = null;
    _byVoice = true;
    _ensureSession();
    _holding = true;
    _heldWords = '';
    _partial = '';
    _set(SessionState.listening);
    final wasOpen = _live != null;
    if (live && await _openLive()) {
      _quiet?.cancel();
      // Only a call already open can hold old words; on a new one this would drop the first ones.
      if (_holding && wasOpen) await _live?.hold();
      return;
    }
    if (!_holding || state != SessionState.listening) return;
    final ready = await _phone.prepare(onStatus: _onPhoneStatus, onError: (e) => _log('stt error $e'));
    if (!_holding || state != SessionState.listening) return;
    if (!ready) {
      _holding = false;
      return _fail('Speech recognition is not available or the microphone was not allowed.');
    }
    _set(SessionState.listening);
    await _phone.listen((words, _) {
      _heldWords = words;
      caption = words;
      notifyListeners();
    });
  }

  /// Let go: sends what was said. The reply is spoken once; it does not listen again.
  /// On a live call the agent ends the turn at once and sends the last words, so none
  /// arrive later as a second request.
  Future<void> holdEnd() async {
    if (!_holding || state != SessionState.listening) return;
    final task = _task;
    _oneShot = true;
    _set(SessionState.thinking);
    final call = _live;
    if (call != null) {
      final last = (await call.release())?.trim() ?? _partial.trim();
      if (!_heldWords.endsWith(last)) _heldWords = '$_heldWords $last';
    } else {
      await _phone.stopListening();
      await Future<void>.delayed(_lastWords);
    }
    if (task != _task) return;
    _holding = false;
    final words = _heldWords.trim();
    if (words.isEmpty) {
      // Let go before the call opened: close it, or it would keep the mic on.
      await _endLive();
      return _set(SessionState.idle);
    }
    await _turn(words);
  }

  /// Ends the conversation; the next message starts a new one.
  Future<void> close() async {
    _stopWaiting();
    _sessionId = '';
    history.clear();
    problem = null;
    await stop();
  }

  /// Shows "can't reach" as soon as the panel opens.
  Future<void> checkServer() async {
    final ok = await _backend.reachable();
    if (ok && problem == Backend.offline) problem = null;
    if (!ok) problem = Backend.offline;
    notifyListeners();
  }

  void dismissProblem() {
    problem = null;
    notifyListeners();
  }

  void _ensureSession() {
    if (_sessionId.isEmpty) {
      _sessionId = List.generate(16, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
    }
  }

  void _show(ChatMessage m) {
    if (m.fromUser) history.clear();
    history.removeWhere((old) => !old.fromUser && !m.fromUser);
    history.add(m);
  }

  Future<void> _listen() async {
    _set(SessionState.listening);
    if (_live != null) return _quietTimer();
    _heard = false;
    await _phone.listen(_onPhoneResult);
  }

  void _onPhoneResult(String words, bool done) {
    if (state != SessionState.listening) return;
    caption = words;
    notifyListeners();
    if (done && words.trim().isNotEmpty) {
      _heard = true;
      _silences = 0;
      _turn(words.trim());
    }
  }

  void _onPhoneStatus(String status) {
    if (_holding || status != 'done' || state != SessionState.listening || _heard) return;
    if (++_silences >= 2) {
      stop();
    } else {
      _listen();
    }
  }

  Future<void> _turn(String text) async {
    _lastSaid = '';
    _show(ChatMessage(true, text));
    final interrupted = _working;
    _supersede();
    _working = true;
    _set(SessionState.thinking);
    final task = _task;
    final reply = await _post({
      'text': text,
      if (interrupted) 'event': {'type': 'interrupted'},
    });
    if (_stopped(task)) return;
    if (reply == null) {
      if (_byVoice) await _say("Sorry, I couldn't reach the assistant.");
      return _fail(problem ?? Backend.offline);
    }
    await _handle(reply, 0, task);
  }

  /// Runs the reply's commands and says it. What the commands did goes back to the
  /// backend while the reply is spoken, so the next step is ready sooner.
  Future<void> _handle(Map<String, dynamic> reply, int depth, int task) async {
    final more = reply['follow'] == true;
    final outcome = await run(reply['commands'] as List<dynamic>? ?? const [], awaitResults: more);
    if (_stopped(task)) return;
    final say = (reply['say'] as String? ?? '').trim();
    final end = reply['end'] == true;
    final asks = say.endsWith('?');
    // A question waits for the user: what the commands did goes with their answer.
    final report = (outcome.worthReporting || more) && !end && !asks;
    final follow = report && depth < maxSteps ? _post({'event': outcome.toJson()}) : null;
    final capped = report && depth >= maxSteps;
    if (follow != null && pointer.value == null) pointer.value = PointerTarget.thinking;
    if (say.isNotEmpty) {
      _show(ChatMessage(false, say));
      if (_byVoice) {
        final spoke = Stopwatch()..start();
        final early = (reply['_spoken'] as String? ?? '').trim();
        final rest = early.isNotEmpty && say.startsWith(early) ? say.substring(early.length).trim() : say;
        await _queueSpeech(rest);
        _log('timing: spoke ${(spoke.elapsedMilliseconds / 1000).toStringAsFixed(1)}s');
        if (_stopped(task)) return;
      } else {
        _set(follow != null ? SessionState.thinking : SessionState.idle);
      }
    }
    if (follow != null) {
      final next = await follow;
      if (_stopped(task)) return;
      if (next != null) return _handle(next, depth + 1, task);
    }
    _working = false;
    if (!say.endsWith('?')) FocusManager.instance.primaryFocus?.unfocus();
    if (capped) _show(const ChatMessage(false, 'I paused here. Say "continue" to go on.'));
    if (end) _sessionId = '';
    if (reply['wait'] == true && !end) return _waitForUser();
    if (_byVoice && !end && !_oneShot) return _listen();
    if (_oneShot) await _endLive();
    _set(SessionState.idle);
  }

  /// Watches the screen while the user does a step by hand; once something changed and
  /// held still, tells the backend. Speaking or typing ends the wait.
  void _waitForUser() {
    _phone.cancelListening();
    final before = _values(discover());
    Map<String, String>? last;
    final until = DateTime.now().add(watchFor);
    waiting = true;
    _set(_live != null ? SessionState.listening : SessionState.idle);
    _watch = Timer.periodic(watchEvery, (_) async {
      final now = _values(discover());
      final changed = [
        for (final k in {...before.keys, ...now.keys})
          if (before[k] != now[k]) k,
      ];
      final settled = changed.isNotEmpty && last != null && mapEquals(last, now);
      last = now;
      final timedOut = DateTime.now().isAfter(until);
      if (!settled && !timedOut) return;
      _stopWaiting();
      _set(SessionState.thinking);
      final task = _task;
      final reply = await _post({
        'event': {'type': settled ? 'user_done' : 'timed_out', 'changed': changed},
      });
      if (_stopped(task)) return;
      if (reply == null) return _fail(problem ?? Backend.offline);
      await _handle(reply, 0, task);
    });
  }

  void _stopWaiting() {
    _watch?.cancel();
    _watch = null;
    waiting = false;
  }

  static Map<String, String> _values(ScreenSnapshot s) => {
        '(screen)': s.screen,
        for (final c in s.controls)
          if (c.kind != 'button') c.id: '${c.value}',
      };

  /// Speaks after anything already queued, so streamed sentences and the rest of the
  /// reply never overlap.
  Future<void> _queueSpeech(String text) {
    final task = _task;
    final over = _talkedOver;
    if (text.isEmpty) return _speech;
    return _speech = _speech.then((_) => task == _task && over == _talkedOver ? _say(spoken(text)) : null).catchError((Object e) => _log('speech failed $e'));
  }

  Future<Map<String, dynamic>?> _post(Map<String, Object?> body) async {
    _ensureSession();
    var heard = '';
    var spokenUpTo = 0;
    void onSay(String words) {
      heard += words;
      final end = sentencesEnd(heard, spokenUpTo);
      if (end <= spokenUpTo) return;
      _queueSpeech(heard.substring(spokenUpTo, end));
      spokenUpTo = end;
    }

    final result = await _backend.turn({
      'session_id': _sessionId,
      'snapshot': discover().toJson(),
      'now': localNow(),
      ...body,
    }, onSay: _byVoice ? onSay : null);
    if (result.problem != null) problem = result.problem;
    final reply = result.reply;
    if (reply != null && spokenUpTo > 0) reply['_spoken'] = heard.substring(0, spokenUpTo);
    return reply;
  }

  Future<void> _say(String text) async {
    _set(SessionState.speaking);
    if (_live == null) return _phone.speak(text);
    _lastSaid = '$_lastSaid $text';
    await _live!.say(text);
    _saidAt = DateTime.now();
  }

  Future<bool> _openLive() {
    if (_opening case final opening?) return opening;
    final opening = _opening = _connectLive().whenComplete(() {
      _opening = null;
      notifyListeners();
    });
    notifyListeners();
    return opening;
  }

  Future<bool> _connectLive() async {
    if (_live != null) return true;
    final generation = _liveGeneration;
    final call = LiveCall(onPartial: _livePartial, onHeard: _liveHeard, onError: _liveError);
    final opened = await call.open();
    if (opened && generation == _liveGeneration) {
      _live = call;
      return true;
    }
    await call.close();
    if (!opened) _log('live call unavailable, using the phone speech engines');
    return false;
  }

  Future<void> _endLive() async {
    _liveGeneration++;
    _quiet?.cancel();
    final call = _live;
    _live = null;
    await call?.close();
  }

  void _quietTimer() {
    _quiet?.cancel();
    _quiet = Timer(liveQuiet, () {
      if (_live != null && state == SessionState.listening && !waiting) stop();
    });
  }

  /// While it speaks and shortly after, only speech mostly not in what it said counts.
  bool _fromUser(String text) {
    final echoing = state == SessionState.speaking || DateTime.now().difference(_saidAt) < _echoWindow;
    return echoing ? !isEcho(text, _lastSaid) : text.trim().isNotEmpty;
  }

  void _livePartial(String text) {
    if (_holding) {
      _partial = text;
      caption = '$_heldWords $text'.trim();
      return notifyListeners();
    }
    if (_oneShot) return;
    _quietTimer();
    if (!_fromUser(text)) return;
    if (state == SessionState.speaking) {
      // A cough or a noise is one word at most: talking over takes two.
      if (text.trim().split(RegExp(r'\s+')).length < 2) return;
      _log('live: user talked over the reply');
      _talkedOver++;
      _live?.hush();
    }
    if (state == SessionState.listening || state == SessionState.speaking) {
      caption = text;
      notifyListeners();
    }
  }

  void _liveHeard(String text) {
    if (_holding) {
      _heldWords = '$_heldWords $text'.trim();
      _partial = '';
      caption = _heldWords;
      return notifyListeners();
    }
    // A hold's reply is under way: what the mic picks up now (its own voice) is not a request.
    if (_oneShot) return;
    _quietTimer();
    if (!_fromUser(text)) return;
    _live?.hush();
    _stopWaiting();
    _turn(text);
  }

  /// A dropped call reconnects once (at most every 30 s); otherwise stops with the reason.
  Future<void> _liveError(String message) async {
    await _endLive();
    if (_byVoice && DateTime.now().difference(_reconnectedAt) > _reconnectEvery) {
      _reconnectedAt = DateTime.now();
      _log('live call dropped, reconnecting');
      if (await _openLive()) {
        if (state == SessionState.listening || state == SessionState.speaking) await _listen();
        return;
      }
    }
    _fail(message);
  }

  void _fail(String message) {
    _working = false;
    _holding = false;
    _endLive();
    problem = message;
    _set(SessionState.idle);
  }

  void _supersede() {
    _task++;
    _working = false;
    pointer.value = null;
  }

  bool _stopped(int task) {
    if (task == _task) return false;
    pointer.value = null;
    return true;
  }

  void _set(SessionState s) {
    state = s;
    caption = '';
    notifyListeners();
  }

  void _log(String m) => debugPrint('COPILOT $m');
}

/// Where the last whole sentence in [text] ends (after [from]), so speech can start
/// on it while the rest is still being written; [from] when there is none yet.
@visibleForTesting
int sentencesEnd(String text, int from) {
  var end = from;
  for (final m in RegExp(r'[.!?](?=\s)|\n').allMatches(text, from)) {
    end = m.end;
  }
  return end;
}

/// A reply as one line, as spoken: list lines become sentences.
String spoken(String text) => text
    .split('\n')
    .map((l) => l.trim().replaceFirst(RegExp(r'^- '), ''))
    .where((l) => l.isNotEmpty)
    .map((l) => RegExp(r'[.!?]$').hasMatch(l) ? l : '$l.')
    .join(' ');

@visibleForTesting
String localNow([DateTime? at]) {
  final t = at ?? DateTime.now();
  final o = t.timeZoneOffset;
  String two(int n) => n.toString().padLeft(2, '0');
  final sign = o.isNegative ? '-' : '+';
  final base = t.toIso8601String().split('.').first;
  return '$base$sign${two(o.inHours.abs())}:${two(o.inMinutes.abs() % 60)}';
}
