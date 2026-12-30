import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../core/actions.dart';
import '../../core/poker_table.dart';
import '../../core/table_view.dart';
import '../../services/settings.dart';
import '../format.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import 'table_controller.dart';

/// How the controls are arranged.
enum BarStyle {
  /// Two rows, for portrait phones.
  stacked(116),

  /// One row, for phones held sideways.
  strip(58),

  /// Everything visible at once, for larger screens.
  panel(124);

  const BarStyle(this.height);
  final double height;

  static BarStyle forSize(Size size) {
    if (size.width >= 720 && size.height >= 560) return panel;
    return size.width > size.height * 1.05 ? strip : stacked;
  }
}

/// The hero's controls: betting on their turn, choices in advance before it,
/// and whatever else the situation calls for.
class ActionBar extends StatefulWidget {
  const ActionBar({
    super.key,
    required this.controller,
    required this.style,
    required this.showKeys,
  });

  final TableController controller;
  final BarStyle style;

  /// Print keyboard shortcuts on the buttons.
  final bool showKeys;

  @override
  State<ActionBar> createState() => ActionBarState();
}

class ActionBarState extends State<ActionBar> {
  String _turn = '';

  /// The bet size controls are open. Always the case in [BarStyle.panel].
  bool _sizing = false;
  int _raiseTo = 0;

  /// An all-in waiting for confirmation.
  PlayerAction? _pending;

  /// Opening the sizes or the all-in question puts new buttons in place of
  /// the old ones.
  final TapGate _gate = TapGate();

  void _swap(VoidCallback change) {
    _gate.shut(TableController.tapGuard);
    setState(change);
  }

  @override
  void dispose() {
    _gate.dispose();
    super.dispose();
  }

  TableController get _c => widget.controller;
  LegalActions? get _legal => _c.showsActions ? _c.view.legal : null;

  bool get _hasSizes {
    final legal = _legal;
    return legal != null &&
        legal.canRaise &&
        legal.maxRaiseTo > legal.minRaiseTo;
  }

  /// Bet sizes move in whole small blinds.
  int get _unit => max(1, _c.view.smallBlind);

  void _sync() {
    final legal = _legal;
    final turn = legal == null ? '' : _c.turnKey;
    if (turn == _turn) return;
    _turn = turn;
    _sizing = false;
    _pending = null;
    if (legal != null && legal.canRaise) _raiseTo = legal.minRaiseTo;
  }

  void _setRaise(int value) {
    final legal = _legal;
    if (legal == null || !legal.canRaise) return;
    setState(() => _raiseTo = value.clamp(legal.minRaiseTo, legal.maxRaiseTo));
  }

  void _step(int direction) {
    final step = max(_unit, _c.view.bigBlind);
    // Land on round amounts, whatever the current size is.
    final next = direction > 0
        ? (_raiseTo ~/ step + 1) * step
        : ((_raiseTo - 1) ~/ step) * step;
    _setRaise(next);
  }

  void _submit(PlayerAction action) {
    final legal = _legal;
    if (legal == null || !_gate.isOpen) return;
    final stack = _c.view.hero?.stack ?? 0;
    final allIn = switch (action.type) {
      ActionType.raise => action.raiseTo >= legal.allInTo,
      ActionType.call => legal.callAmount >= stack,
      _ => false,
    };
    if (allIn && _pending == null && context.read<Settings>().confirmAllIn) {
      _swap(() => _pending = action);
      return;
    }
    _c.act(action);
  }

  void _fold() => _submit(PlayerAction.fold);

  void _checkOrCall() =>
      _submit(_legal!.canCheck ? PlayerAction.check : PlayerAction.call);

  /// Opens the size controls, or bets at once when there is nothing to choose.
  void _raise() {
    if (_hasSizes && widget.style != BarStyle.panel && !_sizing) {
      _swap(() => _sizing = true);
    } else {
      _submit(PlayerAction.raise(_raiseTo));
    }
  }

  /// Keyboard control. Returns whether the key meant something.
  bool handleKey(LogicalKeyboardKey key) {
    final legal = _legal;
    if (legal == null) return false;
    if (_pending case final action?) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        _submit(action);
      } else if (key == LogicalKeyboardKey.escape) {
        _swap(() => _pending = null);
      } else {
        return false;
      }
      return true;
    }
    final sizesOpen = _hasSizes && (_sizing || widget.style == BarStyle.panel);
    switch (key) {
      case LogicalKeyboardKey.keyF:
        _fold();
      case LogicalKeyboardKey.keyC:
        _checkOrCall();
      case LogicalKeyboardKey.keyR when legal.canRaise:
        _raise();
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when _sizing:
        _submit(PlayerAction.raise(_raiseTo));
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowRight
          when sizesOpen:
        _step(1);
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowLeft
          when sizesOpen:
        _step(-1);
      case LogicalKeyboardKey.escape when _sizing:
        _swap(() => _sizing = false);
      case _:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      _sync();
      final legal = _legal;
      final Widget child;
      if (legal == null) {
        child = _Waiting(controller: _c, style: widget.style);
      } else if (_pending case final action?) {
        child = _confirmAllIn(action, legal);
      } else {
        child = switch (widget.style) {
          BarStyle.panel => _panel(legal),
          BarStyle.stacked => _sizing ? _stackedSizing(legal) : _stacked(legal),
          BarStyle.strip => _sizing ? _stripSizing(legal) : _strip(legal),
        };
      }
      return SizedBox(
        height: widget.style.height,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: child,
            ),
          ),
        ),
      );
    },
  );

  // Buttons -----------------------------------------------------------------

  Widget _foldButton() => ActionButton(
    key: const Key('action-fold'),
    title: 'Fold',
    kind: ButtonKind.danger,
    shortcut: widget.showKeys ? 'F' : null,
    onTap: _fold,
  );

  Widget _callButton(LegalActions legal) {
    final allIn = legal.canCall && legal.callAmount >= _c.view.hero!.stack;
    return ActionButton(
      key: const Key('action-call'),
      title: legal.canCheck
          ? 'Check'
          : allIn
          ? 'Call all-in'
          : 'Call',
      amount: legal.canCheck ? null : legal.callAmount,
      kind: ButtonKind.secondary,
      shortcut: widget.showKeys ? 'C' : null,
      onTap: _checkOrCall,
    );
  }

  Widget _raiseButton(LegalActions legal, {required bool withAmount}) {
    final allIn = _raiseTo >= legal.allInTo;
    return ActionButton(
      key: const Key('action-raise'),
      title: withAmount && allIn
          ? 'All-in'
          : legal.isBet
          ? 'Bet'
          : withAmount
          ? 'Raise to'
          : 'Raise',
      amount: withAmount ? _raiseTo : null,
      kind: ButtonKind.primary,
      shortcut: widget.showKeys ? 'R' : null,
      onTap: _raise,
    );
  }

  Widget _confirmButton(LegalActions legal) => ActionButton(
    key: const Key('action-confirm-raise'),
    title: _raiseTo >= legal.allInTo
        ? 'All-in'
        : legal.isBet
        ? 'Bet'
        : 'Raise to',
    amount: _raiseTo,
    kind: ButtonKind.primary,
    onTap: () => _submit(PlayerAction.raise(_raiseTo)),
  );

  Widget _slider(LegalActions legal) => BetSlider(
    min: legal.minRaiseTo,
    max: legal.maxRaiseTo,
    value: _raiseTo,
    unit: _unit,
    onChanged: _setRaise,
  );

  List<Widget> _stepper(LegalActions legal) => [
    StepButton(
      Icons.remove_rounded,
      label: 'Smaller bet',
      onTap: _raiseTo > legal.minRaiseTo ? () => _step(-1) : null,
    ),
    Expanded(child: _slider(legal)),
    StepButton(
      Icons.add_rounded,
      label: 'Bigger bet',
      onTap: _raiseTo < legal.maxRaiseTo ? () => _step(1) : null,
    ),
  ];

  List<Widget> _presets(LegalActions legal, {bool short = true}) => [
    for (final (label, spoken, value) in [
      ('Min', 'Minimum', legal.minRaiseTo),
      (short ? '1/2' : '1/2 pot', 'Half the pot', legal.raiseToForPot(0.5)),
      (
        short ? '3/4' : '3/4 pot',
        'Three quarters of the pot',
        legal.raiseToForPot(0.75),
      ),
      ('Pot', 'The size of the pot', legal.raiseToForPot(1)),
      if (legal.maxRaiseTo >= legal.allInTo)
        ('All-in', 'All-in', legal.maxRaiseTo)
      else
        ('Max', 'Maximum', legal.maxRaiseTo),
    ])
      Expanded(
        child: _PresetButton(
          label,
          spoken: '$spoken, ${Chips.full(value)}',
          selected: value == _raiseTo,
          onTap: () => _setRaise(value),
        ),
      ),
  ];

  Widget _cancel() => StepButton(
    Icons.close_rounded,
    label: 'Back',
    onTap: () => _swap(() => _sizing = false),
  );

  // Arrangements ------------------------------------------------------------

  static List<Widget> _spaced(List<Widget> children, double gap) => [
    for (final (i, child) in children.indexed) ...[
      if (i > 0) SizedBox(width: gap),
      child,
    ],
  ];

  List<Widget> _mainButtons(LegalActions legal, {required bool withAmount}) => [
    Expanded(child: _foldButton()),
    Expanded(child: _callButton(legal)),
    if (legal.canRaise)
      Expanded(child: _raiseButton(legal, withAmount: withAmount)),
  ];

  Widget _stacked(LegalActions legal) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: _TurnLine(controller: _c)),
      const SizedBox(height: 4),
      SizedBox(
        height: 56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _spaced(_mainButtons(legal, withAmount: !_hasSizes), 8),
        ),
      ),
    ],
  );

  Widget _stackedSizing(LegalActions legal) => Column(
    children: [
      Expanded(
        child: Row(
          children: [_cancel(), const SizedBox(width: 14), ..._stepper(legal)],
        ),
      ),
      const SizedBox(height: 4),
      SizedBox(
        height: 56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 7,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced(_presets(legal), 4),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(flex: 4, child: _confirmButton(legal)),
          ],
        ),
      ),
    ],
  );

  Widget _strip(LegalActions legal) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(flex: 2, child: _TurnLine(controller: _c)),
      const SizedBox(width: 8),
      Expanded(
        flex: 5,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _spaced(_mainButtons(legal, withAmount: !_hasSizes), 8),
        ),
      ),
    ],
  );

  Widget _stripSizing(LegalActions legal) => Row(
    children: [
      _cancel(),
      const SizedBox(width: 10),
      Expanded(flex: 5, child: Row(children: _stepper(legal))),
      const SizedBox(width: 6),
      Expanded(
        flex: 5,
        child: SizedBox(
          height: 48,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced(_presets(legal), 4),
          ),
        ),
      ),
      const SizedBox(width: 6),
      SizedBox(width: 112, height: 50, child: _confirmButton(legal)),
    ],
  );

  Widget _panel(LegalActions legal) => Row(
    children: [
      Expanded(
        flex: 5,
        child: _hasSizes
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 46,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _spaced(_presets(legal, short: false), 6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: _stepper(legal)),
                ],
              )
            : _TurnLine(controller: _c),
      ),
      const SizedBox(width: Gap.l),
      Expanded(
        flex: 6,
        child: SizedBox(
          height: 68,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced(_mainButtons(legal, withAmount: true), 10),
          ),
        ),
      ),
    ],
  );

  Widget _confirmAllIn(PlayerAction action, LegalActions legal) {
    final chips = action.type == ActionType.call
        ? legal.callAmount
        : _c.view.hero!.stack;
    final question = Center(
      child: Semantics(
        liveRegion: true,
        child: Text(
          'Put all ${Chips.full(chips)} chips in?',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    );
    final buttons = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        Expanded(
          child: ActionButton(
            title: 'Back',
            kind: ButtonKind.secondary,
            onTap: () => _swap(() => _pending = null),
          ),
        ),
        Expanded(
          child: ActionButton(
            key: const Key('action-confirm-all-in'),
            title: 'All-in',
            kind: ButtonKind.primary,
            onTap: () => _submit(action),
          ),
        ),
      ], 8),
    );
    return _TextAndButtons(
      style: widget.style,
      text: question,
      buttons: buttons,
    );
  }
}

/// One line of text with buttons under or beside it.
class _TextAndButtons extends StatelessWidget {
  const _TextAndButtons({
    required this.style,
    required this.text,
    required this.buttons,
  });

  final BarStyle style;
  final Widget text;
  final Widget buttons;

  @override
  Widget build(BuildContext context) => style == BarStyle.stacked
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: text),
            const SizedBox(height: 4),
            SizedBox(height: 56, child: buttons),
          ],
        )
      : Center(
          child: SizedBox(
            height: style == BarStyle.panel ? 60 : 50,
            child: Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: Gap.l),
                Expanded(child: buttons),
              ],
            ),
          ),
        );
}

/// What the hero is facing.
class _TurnLine extends StatelessWidget {
  const _TurnLine({required this.controller});
  final TableController controller;

  @override
  Widget build(BuildContext context) {
    final view = controller.view;
    final legal = view.legal;
    final text = legal == null || legal.canCheck
        ? 'Your turn'
        : 'Your turn, ${Chips.full(legal.callAmount)} to call';
    return Center(
      child: Semantics(
        liveRegion: true,
        label: '$text. Pot ${Chips.full(view.potTotal)}.',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium!
                .copyWith(color: Brand.brassHi),
          ),
        ),
      ),
    );
  }
}

/// The bar while the hero has no decision to make.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.controller, required this.style});
  final TableController controller;
  final BarStyle style;

  @override
  Widget build(BuildContext context) {
    final view = controller.view;
    final hero = view.hero;
    final session = controller.session;

    Widget offer(String text, String button, VoidCallback onTap, {Key? key}) =>
        _TextAndButtons(
          style: style,
          text: _Info(text),
          buttons: Center(
            child: SizedBox(
              width: 280,
              child: ActionButton(
                key: key,
                title: button,
                kind: ButtonKind.primary,
                onTap: onTap,
              ),
            ),
          ),
        );

    if (controller.heroPlace != null && !controller.showsFinale) {
      return offer(
        view.gameOver ? 'The game is over' : 'Watching the others play',
        'Standings',
        controller.reopenFinale,
      );
    }
    if (hero != null && hero.busted && view.config.rebuysEnabled) {
      return offer(
        'You are out of chips.',
        'Buy in for ${Chips.full(view.config.startingStack)}',
        session.rebuy,
        key: const Key('rebuy'),
      );
    }
    if (hero != null && hero.sittingOut) {
      return offer(
        controller.isTournament
            ? 'You are away. Your hands are folded for you.'
            : 'You are sitting out.',
        "I'm back",
        () => session.setSittingOut(false),
        key: const Key('im-back'),
      );
    }
    if (controller.canPreAct) {
      return _PreActions(controller: controller, style: style);
    }
    return _Info(_statusText(view));
  }

  String _statusText(TableView v) {
    if (v.paused) return 'The game is paused';
    if (v.handNumber == 0) return 'Shuffling up';
    if (v.phase == HandPhase.complete) return 'Next hand coming up';
    if (v.phase == HandPhase.idle) return 'Waiting for players';
    if (v.toAct >= 0 && v.toAct != v.heroSeat) {
      return 'Waiting for ${v.seats[v.toAct]!.player.name}';
    }
    return '';
  }
}

class _Info extends StatelessWidget {
  const _Info(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium!
          .copyWith(color: Brand.mist),
    ),
  );
}

/// Choices the hero can make before it is their turn.
class _PreActions extends StatelessWidget {
  const _PreActions({required this.controller, required this.style});
  final TableController controller;
  final BarStyle style;

  @override
  Widget build(BuildContext context) {
    final call = controller.toCall;
    final options = [
      (PreAction.checkOrFold, call == 0 ? 'Check / fold' : 'Fold'),
      if (!controller.callIsAllIn) ...[
        (
          PreAction.checkOrCall,
          call == 0 ? 'Check' : 'Call ${Chips.compact(call)}',
        ),
        (PreAction.callAny, 'Call any'),
      ],
    ];
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: options.length == 1 ? 180 : 560),
        child: SizedBox(
          height: 48,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (action, label)) in options.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _PreActionButton(
                    label,
                    on: controller.preAction == action,
                    onTap: () => controller.choosePreAction(
                      controller.preAction == action ? null : action,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreActionButton extends StatelessWidget {
  const _PreActionButton(this.label, {required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: 'When it is my turn: $label',
    toggled: on,
    builder: (context, state) => AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: on
            ? Brand.chosen
            : state.active
            ? Brand.slateHi
            : Brand.slate,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? Brand.brass : Brand.line),
      ),
      child: Row(
        children: [
          Icon(
            on
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank_rounded,
            size: 18,
            color: on ? Brand.brass : Brand.mist,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: Type.figure.copyWith(
                  fontSize: 16,
                  color: on ? Brand.brassHi : Brand.text,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _PresetButton extends StatelessWidget {
  const _PresetButton(
    this.label, {
    required this.spoken,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String spoken;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: spoken,
    selected: selected,
    focusRadius: 10,
    builder: (context, state) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: selected
            ? Brand.chosen
            : state.active
            ? Brand.slateHi
            : Brand.slate,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: selected ? Brand.brass : Brand.line),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: Type.figure.copyWith(
            fontSize: 17,
            color: selected ? Brand.brassHi : Brand.text,
          ),
        ),
      ),
    ),
  );
}

/// A large button with an optional amount and keyboard hint.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.title,
    required this.kind,
    required this.onTap,
    this.amount,
    this.shortcut,
  });

  final String title;
  final int? amount;
  final ButtonKind kind;
  final VoidCallback onTap;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final color = switch (kind) {
      ButtonKind.primary => Brand.onBrass,
      ButtonKind.danger => Felt.ivory,
      _ => Brand.text,
    };
    return Pressable(
      onTap: onTap,
      sound: false,
      label: amount == null ? title : '$title ${Chips.full(amount!)}',
      focusRadius: 14,
      builder: (context, state) => Container(
        decoration: AppButton.surface(kind, state),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Stack(
          children: [
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (amount != null)
                        TextSpan(text: ' ${Chips.short(amount!)}'),
                    ],
                  ),
                  style: Type.figure.copyWith(fontSize: 20, color: color),
                ),
              ),
            ),
            if (shortcut != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    shortcut!,
                    textScaler: TextScaler.noScaling,
                    style: Type.figure.copyWith(
                      fontSize: 11,
                      color: color.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Chooses a bet size. The scale is stretched at the low end, where most bets
/// are, so that deep stacks stay easy to handle.
class BetSlider extends StatelessWidget {
  const BetSlider({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.unit,
    required this.onChanged,
  });

  final int min;
  final int max;
  final int value;

  /// Sizes in between are rounded to this.
  final int unit;
  final ValueChanged<int> onChanged;

  double get _position => max == min ? 0 : sqrt((value - min) / (max - min));

  int _valueAt(double position) {
    if (position >= 1) return max;
    final raw = min + (max - min) * position * position;
    return ((raw / unit).round() * unit).clamp(min, max);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    // The arrow keys belong to the table, see ActionBarState.handleKey.
    child: ExcludeFocus(
      child: Slider(
        value: _position.clamp(0.0, 1.0),
        semanticFormatterCallback: (p) => Chips.full(_valueAt(p)),
        onChanged: (p) => onChanged(_valueAt(p)),
      ),
    ),
  );
}
