import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../conversation/session.dart';
import '../copilot.dart';
import '../core/pointer.dart';
import 'buttons.dart';
import 'copilot_theme.dart';
import 'cursor.dart';

/// The copilot over every page; put it in `MaterialApp.builder`'s Stack. A small
/// draggable button opens a compact panel (the last request and its answer) that
/// floats anywhere it is dragged. While the copilot acts the panel fades away and a
/// cursor shows where it taps and fills.
class CopilotFloater extends StatefulWidget {
  const CopilotFloater({super.key});

  @override
  State<CopilotFloater> createState() => _CopilotFloaterState();
}

class _CopilotFloaterState extends State<CopilotFloater> {
  Offset? _inset;
  Offset? _pos;
  double _height = 120;
  final _panelKey = GlobalKey();
  bool _acting = false;
  bool _held = false;
  Timer? _back;
  Timer? _noteTimer;
  ChatMessage? _seen;
  static const _hold = Duration(milliseconds: 1200);
  late CopilotTheme _t;
  bool _open = false;
  bool _pressing = false;
  bool _connecting = false;
  bool _lingering = false;
  bool _asked = false;
  Timer? _linger;
  static const _lingerFor = Duration(seconds: 8);
  final _session = CopilotSession.instance;
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    pointer.removeListener(_dodge);
    _session.removeListener(_follow);
    _focus.removeListener(_rebuild);
    _back?.cancel();
    _noteTimer?.cancel();
    _linger?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    _focus.unfocus();
    _session.send(text);
  }

  void _openPanel() {
    setState(() {
      _open = true;
      _held = _busy;
      _asked = _session.onCall || _lingering;
    });
    _session.checkServer();
  }

  /// The user is writing: the panel stays put whatever the copilot does.
  bool get _typing => _input.text.isNotEmpty || _focus.hasFocus;

  bool get _busy => _acting || _session.state == SessionState.thinking;

  bool get _away => !_typing && !_held && _acting;

  void _minimize() {
    _asked = false;
    _session.stop();
    _focus.unfocus();
    setState(() => _open = false);
  }

  void _close() {
    _asked = false;
    _session.close();
    _focus.unfocus();
    setState(() => _open = false);
  }

  @override
  void initState() {
    super.initState();
    pointer.addListener(_dodge);
    _session.addListener(_follow);
    _focus.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// The panel opens only when the copilot needs the user (a question, a step to do by
  /// hand, a problem) and the user was typing; a spoken request is answered by voice. Work and short answers show on the cursor's tag; a task that
  /// ends without a question closes the panel to the launcher.
  void _follow() {
    final s = _session;
    if (!mounted) return;
    if (_pressing && _connecting && !s.connecting) HapticFeedback.selectionClick();
    _connecting = s.connecting;
    if (s.onCall || _lingering || s.byVoice) return _followCall();
    if (s.state == SessionState.thinking) {
      final now = pointer.value;
      if (now != null && !now.press && !identical(now, PointerTarget.thinking)) pointer.value = null;
      return setState(() {});
    }
    if (identical(pointer.value, PointerTarget.thinking)) pointer.value = null;
    if (!_busy) _held = false;
    final answer = s.history.where((m) => !m.fromUser).lastOrNull;
    final needsUser = s.problem != null ||
        s.waiting ||
        (answer != null && (answer.text.trim().endsWith('?') || answer.text.contains('\n')));
    final fresh = answer != null && !identical(answer, _seen);
    if (fresh) _seen = answer;
    if (fresh && !needsUser && _acting) {
      if (!_typing) _open = false;
      _noteTimer?.cancel();
      pointer.value = PointerTarget(null, answer.text, press: false);
      _noteTimer = Timer(Duration(milliseconds: 1800 + 50 * answer.text.length), () {
        if (pointer.value?.press == false) pointer.value = null;
      });
    } else if (needsUser || fresh) {
      _noteTimer?.cancel();
      if (pointer.value?.press == false) pointer.value = null;
      _open = true;
    }
    setState(() {});
  }

  /// On a call the user is not typing: no panel; what is heard and answered shows in a
  /// bubble beside the launcher, and stays a moment after the call ends.
  void _followCall() {
    final s = _session;
    if (s.onCall) {
      _linger?.cancel();
      _lingering = true;
      if (!_typing && !_asked) _open = false;
    } else {
      _linger ??= Timer(_lingerFor, () {
        _linger = null;
        if (mounted) setState(() => _lingering = false);
      });
    }
    if (identical(pointer.value, PointerTarget.thinking) && s.state != SessionState.thinking) pointer.value = null;
    setState(() {});
  }

  /// A small note beside the launcher: what is heard, then the answer in a line or
  /// three. Tap it for the panel with everything.
  Widget _callBubble(BuildContext context) {
    final s = _session;
    final size = MediaQuery.sizeOf(context);
    final inset = _inset ?? _t.launcherInset;
    final onLeft = size.width - inset.dx - _t.launcherSize >= inset.dx;
    final answer = s.problem ?? s.history.where((m) => !m.fromUser).lastOrNull?.text;
    final style = TextStyle(fontSize: 12.5, height: 1.3, color: s.problem != null ? _t.error : _t.text);
    final muted = style.copyWith(color: _t.mutedText);
    final (text, textStyle, lines) = switch (_pressing ? SessionState.listening : s.state) {
      SessionState.listening when s.connecting => ('Connecting…', muted, 1),
      SessionState.listening when s.caption.isNotEmpty => (s.caption, muted.copyWith(fontStyle: FontStyle.italic), 2),
      SessionState.thinking => ('…', muted, 1),
      SessionState.listening => ('Listening', muted, 1),
      _ when answer != null => (spoken(answer), style, 3),
      _ => (null, muted, 1),
    };
    if (text == null) return const SizedBox.shrink();
    const tail = Radius.circular(5);
    const round = Radius.circular(16);
    return Positioned(
      right: onLeft ? inset.dx + _t.launcherSize + 6 : null,
      left: onLeft ? null : size.width - inset.dx + 6,
      bottom: inset.dy + 6,
      child: GestureDetector(
        onTap: _openPanel,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 220),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: _t.surface,
              borderRadius: BorderRadius.only(
                topLeft: round,
                topRight: round,
                bottomLeft: onLeft ? round : tail,
                bottomRight: onLeft ? tail : round,
              ),
              boxShadow: [BoxShadow(color: _t.shadow, blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_pressing || s.state == SessionState.listening) ...[
                Container(width: 6, height: 6, decoration: BoxDecoration(color: _t.accent, shape: BoxShape.circle)),
                const SizedBox(width: 7),
              ],
              Flexible(child: Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: textStyle)),
            ]),
          ),
        ),
      ),
    );
  }

  /// Out of the way while the copilot acts; back once it has been still a moment
  /// (several steps in a row keep it hidden).
  void _dodge() {
    _back?.cancel();
    if (pointer.value != null) {
      if (!_acting) setState(() => _acting = true);
    } else {
      _back = Timer(_hold, () {
        if (mounted) {
          setState(() {
            _acting = false;
            _held = false;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!MusoCopilot.enabled) return const SizedBox.shrink();
    _t = MusoCopilot.theme ?? CopilotTheme.fromColorScheme(Theme.of(context).colorScheme);
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(child: CopilotCursor(theme: _t)),
        if (_open) _panelAt(context),
        if (!_open || _away) _launcher(context),
        if (!_open && (_pressing || (!_acting && (_session.onCall || _lingering)))) _callBubble(context),
      ]),
    );
  }

  Widget _launcher(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final inset = _inset ?? _t.launcherInset;
    return Positioned(
      right: inset.dx,
      bottom: inset.dy,
      child: GestureDetector(
        onPanUpdate: (d) => setState(() {
          _inset = Offset(
            (inset.dx - d.delta.dx).clamp(0, size.width - _t.launcherSize - 4),
            (inset.dy - d.delta.dy).clamp(0, size.height - 120),
          );
        }),
        onLongPressStart: (_) {
          HapticFeedback.mediumImpact();
          setState(() => _pressing = true);
          _session.holdStart();
        },
        onLongPressEnd: (_) {
          setState(() => _pressing = false);
          _session.holdEnd();
        },
        onLongPressCancel: () {
          if (!_pressing) return;
          setState(() => _pressing = false);
          _session.holdEnd();
        },
        child: RoundButton(
          size: _t.launcherSize,
          color: _t.accent,
          iconColor: _t.onAccent,
          icon: _pressing || (_session.onCall && _session.state == SessionState.listening) ? Icons.mic_rounded : _t.launcherIcon,
          label: 'Open ${MusoCopilot.title}',
          onTap: _openPanel,
        ),
      ),
    );
  }

  /// Floats anywhere: drag it by its body; it grows upward from where it is left and
  /// stays above the keyboard.
  Widget _panelAt(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final width = math.min(size.width - 20, 380.0);
    final height = _height;
    final away = _away;
    final want = _pos ?? Offset(size.width - width - 10, 10);
    final at = Offset(
      want.dx.clamp(10, size.width - width - 10),
      want.dy.clamp(keyboard + 10, math.max(keyboard + 10, size.height - pad.top - 6 - height)),
    );
    return Positioned(
      left: at.dx,
      bottom: at.dy,
      width: width,
      child: IgnorePointer(
        ignoring: away,
        child: AnimatedOpacity(
          opacity: away ? 0 : 1,
          duration: const Duration(milliseconds: 220),
          child: AnimatedScale(
            scale: away ? 0.92 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: GestureDetector(
              onPanUpdate: (d) => setState(() {
                _height = _panelKey.currentContext?.size?.height ?? _height;
                _pos = Offset(at.dx + d.delta.dx, at.dy - d.delta.dy);
              }),
              child: Theme(
                data: Theme.of(context).copyWith(
                  inputDecorationTheme: const InputDecorationTheme(),
                  textSelectionTheme: TextSelectionThemeData(
                    cursorColor: _t.accent,
                    selectionColor: _t.accent.withValues(alpha: 0.2),
                    selectionHandleColor: _t.accent,
                  ),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.max(160, size.height - pad.top - 6 - at.dy)),
                  child: Material(
                    key: _panelKey,
                    color: _t.surface,
                    elevation: 10,
                    shadowColor: _t.shadow,
                    borderRadius: BorderRadius.circular(_t.panelRadius),
                    clipBehavior: Clip.antiAlias,
                    child: ListenableBuilder(listenable: _session, builder: (context, _) => _panel()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The last request and its answer as two bubbles, then the input bar. While
  /// listening the request bubble shows what is heard; a problem replaces the answer.
  Widget _panel() {
    final s = _session;
    final asked = s.state == SessionState.listening && s.caption.isNotEmpty
        ? s.caption
        : s.history.where((m) => m.fromUser).lastOrNull?.text;
    final answer = s.problem ?? s.history.where((m) => !m.fromUser).lastOrNull?.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 2, 0),
          child: Row(children: [
            Icon(_t.launcherIcon, size: 14, color: _t.accent),
            const SizedBox(width: 6),
            Expanded(
              child:
                  Text(MusoCopilot.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _t.text)),
            ),
            FlatIconButton(
                icon: Icons.keyboard_arrow_down_rounded, color: _t.mutedText, label: 'Minimise', onTap: _minimize),
            FlatIconButton(icon: Icons.close_rounded, color: _t.mutedText, label: 'End conversation', onTap: _close),
          ]),
        ),
        if (asked != null || answer != null)
          Flexible(
            child: SingleChildScrollView(
              reverse: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
                child: Column(children: [
                  if (asked != null) _bubble(asked, fromUser: true),
                  if (answer != null)
                    _bubble(answer,
                        fromUser: false, error: s.problem != null, onTap: s.problem != null ? s.dismissProblem : null),
                ]),
              ),
            ),
          ),
        Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 10), child: _inputRow()),
      ],
    );
  }

  Widget _bubble(String text, {required bool fromUser, bool error = false, VoidCallback? onTap}) => Align(
        alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: fromUser ? _t.accent : _t.subtle,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(14),
                topRight: const Radius.circular(14),
                bottomLeft: Radius.circular(fromUser ? 14 : 4),
                bottomRight: Radius.circular(fromUser ? 4 : 14),
              ),
            ),
            child: fromUser
                ? Text(text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, height: 1.35, color: _t.onAccent))
                : _answer(text, TextStyle(fontSize: 13.5, height: 1.35, color: error ? _t.error : _t.text)),
          ),
        ),
      );

  /// An answer in full (the panel scrolls); lines starting "- " are shown as a list.
  Widget _answer(String text, TextStyle style) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          line.startsWith('- ')
              ? Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('•  ', style: style.copyWith(color: _t.accent, fontWeight: FontWeight.w700)),
                    Expanded(child: _fact(line.substring(2), style)),
                  ]),
                )
              : Text(line, style: style),
      ],
    );
  }

  /// "Status: Pending" with the part before the colon in bold.
  Widget _fact(String line, TextStyle style) {
    final colon = line.indexOf(': ');
    if (colon <= 0 || colon > 30) return Text(line, style: style);
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(text: line.substring(0, colon + 1), style: const TextStyle(fontWeight: FontWeight.w600)),
      TextSpan(text: line.substring(colon + 1)),
    ]));
  }

  /// What the field says while empty: the state, so no separate status line is needed.
  String _hint() => switch (_session.state) {
        _ when _session.waiting => 'Waiting for you…',
        SessionState.listening when _session.connecting => 'Connecting…',
        SessionState.listening => 'Listening…',
        SessionState.thinking => 'Working…',
        SessionState.speaking => 'Speaking…',
        SessionState.idle => MusoCopilot.hint,
      };

  /// One button: the mic while the field is empty, send once something is typed,
  /// stop while listening.
  Widget _inputRow() {
    final s = _session;
    return Container(
      height: 44,
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(color: _t.subtle, borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        Expanded(child: _textBox()),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _input,
          builder: (context, value, _) {
            if (s.state == SessionState.thinking) {
              return Semantics(
                button: true,
                label: 'Stop',
                child: GestureDetector(
                  onTap: s.stop,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SizedBox.square(
                      dimension: 20,
                      child: Stack(alignment: Alignment.center, children: [
                        CircularProgressIndicator(strokeWidth: 2, color: _t.accent),
                        Icon(Icons.stop_rounded, size: 12, color: _t.accent),
                      ]),
                    ),
                  ),
                ),
              );
            }
            final listening = s.state == SessionState.listening;
            if (value.text.trim().isNotEmpty && !listening) {
              return RoundButton(
                  size: 36,
                  color: _t.accent,
                  icon: Icons.arrow_upward_rounded,
                  iconColor: _t.onAccent,
                  label: 'Send',
                  elevation: 0,
                  onTap: _send);
            }
            final speaking = s.state == SessionState.speaking;
            return RoundButton(
              size: 36,
              elevation: 0,
              color: listening ? _t.error : (speaking ? _t.speaking : _t.accent),
              iconColor: _t.onAccent,
              icon: listening ? Icons.stop_rounded : Icons.mic_rounded,
              label: listening ? 'Stop listening' : (speaking ? 'Interrupt and talk' : 'Talk instead'),
              onTap: () {
                _focus.unfocus();
                s.toggle();
              },
            );
          },
        ),
      ]),
    );
  }

  /// The panel sits above the Navigator, so the field gets its own Overlay for its
  /// copy/paste menu.
  Widget _textBox() => Overlay(initialEntries: [
        OverlayEntry(
          builder: (_) => ListenableBuilder(
            listenable: _session,
            builder: (context, child) {
              final listening = _session.state == SessionState.listening;
              return Center(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  enabled: !listening,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: TextStyle(fontSize: 14, color: _t.text),
                  cursorColor: _t.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    hintText: _hint(),
                    hintStyle: TextStyle(fontSize: 14, color: _t.mutedText),
                  ),
                ),
              );
            },
          ),
        ),
      ]);
}
