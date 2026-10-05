import 'package:flutter/material.dart';

import '../game/board.dart';
import '../game/knights.dart';
import '../game/levels.dart';
import '../l10n/l10n.dart';
import '../services/progress.dart';
import '../services/share.dart';
import '../widgets/board_3d.dart';
import '../widgets/game_ui.dart';
import 'help.dart';
import 'routes.dart';

const _hintColor = Color(0xFF43A047);
const _attackColor = Color(0xAAB71C1C);

/// Cavalos sem Ataque: colocar o máximo de cavalos sem que se ataquem.
class KnightsGameScreen extends StatefulWidget {
  final LevelRef level;

  const KnightsGameScreen({super.key, required this.level});

  @override
  State<KnightsGameScreen> createState() => _KnightsGameScreenState();
}

class _KnightsGameScreenState extends State<KnightsGameScreen> with GameClock {
  final _placed = <Pos>{};
  final _history = <Set<Pos>>[];
  final _boardKey = GlobalKey<Board3DState>();
  late final KnightsLevel _level = generateKnights(
    widget.level.n,
    widget.level.number,
    variant: widget.level.variant,
  );
  Pos? _highlight;
  int _hints = 0;
  bool _won = false;

  /// O olho (casas atacadas) foi usado nesta partida: no máximo 2 estrelas.
  bool _attacksShown = false;

  String get _saveKey => widget.level.key;

  int get n => _level.n;

  Set<Pos> get _conflicts => {
    for (final a in _placed)
      for (final b in _placed)
        if (knightAttacks(a, b)) a,
  };

  bool get _solved => _placed.length == _level.target && _conflicts.isEmpty;

  @override
  void initState() {
    super.initState();
    var from = 0;
    final saved = Progress.instance.savedGame(_saveKey);
    if (saved != null &&
        saved.fits(n) &&
        !saved.cells.any(_level.blocked.contains)) {
      _placed.addAll(saved.cells);
      if (_solved) {
        _placed.clear();
      } else {
        _hints = saved.hints;
        _attacksShown = saved.attacksShown;
        from = saved.seconds;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showSnack(context, context.l10n.gameResumed);
        });
      }
    }
    _attacksShown |= Progress.instance.showAttacks;
    startClock(from: from);
  }

  @override
  void dispose() {
    _save();
    super.dispose();
  }

  /// Guarda a partida para continuar depois (sair do app ou recarregar).
  void _save() {
    if (_won) return;
    final progress = Progress.instance;
    if (_placed.isEmpty && _hints == 0) {
      progress.clearSavedGame(_saveKey);
      return;
    }
    progress.saveGame(
      _saveKey,
      SavedGame(
        cells: _placed.toList(),
        hints: _hints,
        seconds: seconds,
        attacksShown: _attacksShown,
      ),
    );
  }

  void _toggle(Pos p) {
    if (_won || _level.blocked.contains(p)) return;
    setState(() {
      _history.add({..._placed});
      if (!_placed.remove(p)) _placed.add(p);
      _highlight = null;
    });
    if (_solved) {
      _onWin();
    } else {
      _save();
    }
  }

  void _undo() {
    setState(() {
      _placed
        ..clear()
        ..addAll(_history.removeLast());
      _highlight = null;
    });
    _save();
  }

  void _restart() {
    setState(() {
      _placed.clear();
      _history.clear();
      _highlight = null;
      _hints = 0;
      _won = false;
      _attacksShown = Progress.instance.showAttacks;
    });
    Progress.instance.clearSavedGame(_saveKey);
    startClock();
  }

  void _toggleAttacks() {
    final on = !Progress.instance.showAttacks;
    setState(() {
      Progress.instance.showAttacks = on;
      if (on) _attacksShown = true;
    });
    if (on) showSnack(context, context.l10n.attacksCostStar);
    _save();
  }

  Future<void> _hint() async {
    final hint = knightsHint(_level, _placed);
    if (hint == null) return;
    String message() => switch (hint) {
      PlaceHint() => context.l10n.hintPlaceKnight,
      RemoveHint() => context.l10n.hintRemoveKnight,
    };
    // A dica atual ainda vale (o tabuleiro não mudou): mostra de novo, grátis.
    if (_highlight == hint.pos) return showSnack(context, message());
    if (!await requestHint(context) || !mounted) return;
    setState(() {
      _hints++;
      _highlight = hint.pos;
    });
    _save();
    showSnack(context, message());
  }

  Future<void> _onWin() async {
    stopClock();
    setState(() => _won = true);
    final action = await finishLevel(
      context,
      level: widget.level,
      hintsUsed: _hints,
      seconds: seconds,
      attacksShown: _attacksShown,
      board: ShareBoard(
        n: n,
        blocked: _level.blocked,
        pitch: knightPitch,
        pieces: [
          for (final p in _placed)
            BoardPiece(p, p, PieceKind.knight, PieceRole.player),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case WinAction.next:
        openLevel(context, widget.level.next!, replace: true);
      case WinAction.again:
        _restart();
      case WinAction.menu:
        Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bad = _conflicts;
    final showAttacks = Progress.instance.showAttacks && !_won;
    return GameScaffold(
      title: widget.level.daily
          ? context.l10n.dailyTitle
          : context.l10n.levelTitle(widget.level.number, n),
      boardKey: _boardKey,
      onRestart: _restart,
      onHelp: () => showModeHelp(context, GameMode.knights),
      onUndo: _history.isEmpty || _won ? null : _undo,
      onHint: _won ? null : _hint,
      notice: _attacksShown && !_won ? context.l10n.attacksNotice : null,
      extraActions: [
        IconButton(
          tooltip: Progress.instance.showAttacks
              ? context.l10n.hideAttacks
              : context.l10n.showAttacks,
          onPressed: _toggleAttacks,
          icon: Icon(
            Progress.instance.showAttacks
                ? Icons.visibility
                : Icons.visibility_off,
          ),
        ),
      ],
      stats: [
        GameStat(
          Icons.timer_outlined,
          formatTime(seconds),
          context.l10n.statTime,
        ),
        GameStat(
          Icons.emoji_events_outlined,
          '${_placed.length} / ${_level.target}',
          context.l10n.statKnights,
        ),
        GameStat(
          Icons.lightbulb_outline,
          '$_hints',
          context.l10n.statHintsUsed,
        ),
      ],
      board: Board3D(
        key: _boardKey,
        n: n,
        blocked: _level.blocked,
        pieces: [
          for (final p in _placed)
            BoardPiece(
              p,
              p,
              PieceKind.knight,
              bad.contains(p) ? PieceRole.conflict : PieceRole.player,
            ),
        ],
        marks: [
          if (showAttacks)
            for (final k in _placed)
              for (final q in knightMoves(n, k, _level.blocked))
                if (!_placed.contains(q))
                  CellMark(
                    q,
                    MarkKind.dot,
                    _attackColor,
                    label: context.l10n.a11yAttacked,
                  ),
          if (_highlight != null)
            CellMark(
              _highlight!,
              MarkKind.frame,
              _hintColor,
              label: context.l10n.a11yHint,
            ),
        ],
        celebrate: _won,
        pitch: knightPitch,
        onTap: _toggle,
      ),
    );
  }
}
