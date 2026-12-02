import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// While a text field inside [child] has focus and the soft keyboard is
/// showing, the first tap anywhere in [child] outside that field only ends
/// the editing (unfocus, the keyboard closes): the tapped control (another
/// field, a picker, a chip, a switch, a slider) does not act. The next tap
/// works normally (owner, round 6). With the keyboard hidden (Android Back
/// keeps the focus; a hardware keyboard) taps act at once and the form's
/// tap-outside handling still unfocuses the field.
///
/// It joins the gesture arena of every pointer that goes down outside the
/// focused field and claims the pointer when it lifts, so the controls under
/// it lose; a drag is claimed earlier by the scroll view, so scrolling still
/// works. Taps inside the focused field (moving the caret, selecting) and
/// everything outside [child] (app bar Back, the bottom Save or timer bar)
/// are untouched. A long press wins before the finger lifts, so it acts on
/// the first try.
///
/// A control that acts on tap-down before the arena is decided (Slider
/// moves at the press timeout) asks [endingEditing] and ignores the change
/// while the blocked pointer is down.
class FirstTapEndsEditing extends StatefulWidget {
  /// Guards the taps on [child].
  const FirstTapEndsEditing({required this.child, super.key});

  /// The form body.
  final Widget child;

  /// Whether a pointer that only ends the editing is down on the form around
  /// [context], from its PointerDown until its tap is decided.
  static bool endingEditing(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<_EndingEditingScope>()
          ?.ending
          .value ??
      false;

  @override
  State<FirstTapEndsEditing> createState() => _FirstTapEndsEditingState();
}

class _FirstTapEndsEditingState extends State<FirstTapEndsEditing> {
  final _ending = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _ending.dispose();
    super.dispose();
  }

  /// The window, read live: the body's MediaQuery has no bottom inset
  /// (Scaffold removes it when it resizes the body for the keyboard).
  FlutterView? _view;

  /// Whether a pointer down at [global] should only end the editing: the
  /// soft keyboard is showing, a text field below this widget has focus and
  /// the pointer is outside its tap region (the whole decorated field, not
  /// only the editable text).
  bool _blocks(Offset global) {
    final keyboard = _view?.viewInsets.bottom ?? 0;
    if (keyboard <= 0) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted) return false;
    if (focused.findAncestorStateOfType<EditableTextState>() == null) {
      return false;
    }
    RenderObject? field;
    var inside = false;
    focused.visitAncestorElements((element) {
      if (element == context) {
        inside = true;
        return false;
      }
      final widget = element.widget;
      // The outermost member of the text-field group is the field itself.
      if (widget is TapRegion && widget.groupId == EditableText) {
        field = element.renderObject;
      }
      return true;
    });
    if (!inside) return false;
    final box = field ?? focused.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return true;
    return !(Offset.zero & box.size).contains(box.globalToLocal(global));
  }

  void _endEditing() => FocusManager.instance.primaryFocus?.unfocus();

  void _setEnding(bool value) => _ending.value = value;

  @override
  Widget build(BuildContext context) {
    _view = View.of(context);
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _EndEditingTap: GestureRecognizerFactoryWithHandlers<_EndEditingTap>(
          () => _EndEditingTap(debugOwner: this),
          (recognizer) => recognizer
            ..blocks = _blocks
            ..onTap = _endEditing
            ..onTracking = _setEnding,
        ),
      },
      child: _EndingEditingScope(ending: _ending, child: widget.child),
    );
  }
}

/// Shares the "ending editing" state with the controls in the form body.
class _EndingEditingScope extends InheritedWidget {
  const _EndingEditingScope({required this.ending, required super.child});

  final ValueListenable<bool> ending;

  @override
  bool updateShouldNotify(_EndingEditingScope old) => ending != old.ending;
}

/// Joins the arena only for the pointers [blocks] accepts and wins it when
/// the pointer lifts (a tap), before the arena sweep would pick the control
/// under it. A drag recognizer that accepts first makes it lose.
class _EndEditingTap extends OneSequenceGestureRecognizer {
  _EndEditingTap({super.debugOwner});

  bool Function(Offset global) blocks = _never;
  VoidCallback onTap = _nothing;

  /// True from a blocked PointerDown until the tap is decided.
  ValueChanged<bool> onTracking = _ignore;

  static bool _never(Offset _) => false;
  static void _nothing() {}
  static void _ignore(bool _) {}

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    onTracking(true);
  }

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      super.isPointerAllowed(event) && blocks(event.position);

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent) {
      resolve(GestureDisposition.accepted);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    onTracking(false);
    onTap();
  }

  @override
  void rejectGesture(int pointer) {
    onTracking(false);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) => onTracking(false);

  @override
  String get debugDescription => 'end editing tap';
}
