import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// While a text field inside [child] has focus, the first tap anywhere in
/// [child] outside that field only ends the editing (unfocus, the keyboard
/// closes): the tapped control (another field, a picker, a chip, a switch)
/// does not act. The next tap works normally (owner, round 6).
///
/// It joins the gesture arena of every pointer that goes down outside the
/// focused field and claims the pointer when it lifts, so the controls under
/// it lose; a drag is claimed earlier by the scroll view, so scrolling still
/// works. Taps inside the focused field (moving the caret, selecting) and
/// everything outside [child] (app bar Back, the bottom Save or timer bar)
/// are untouched.
class FirstTapEndsEditing extends StatefulWidget {
  /// Guards the taps on [child].
  const FirstTapEndsEditing({required this.child, super.key});

  /// The form body.
  final Widget child;

  @override
  State<FirstTapEndsEditing> createState() => _FirstTapEndsEditingState();
}

class _FirstTapEndsEditingState extends State<FirstTapEndsEditing> {
  /// Whether a pointer down at [global] should only end the editing: a text
  /// field below this widget has focus and the pointer is outside its tap
  /// region (the whole decorated field, not only the editable text).
  bool _blocks(Offset global) {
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

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    gestures: {
      _EndEditingTap: GestureRecognizerFactoryWithHandlers<_EndEditingTap>(
        () => _EndEditingTap(debugOwner: this),
        (recognizer) => recognizer
          ..blocks = _blocks
          ..onTap = _endEditing,
      ),
    },
    child: widget.child,
  );
}

/// Joins the arena only for the pointers [blocks] accepts and wins it when
/// the pointer lifts (a tap), before the arena sweep would pick the control
/// under it. A drag recognizer that accepts first makes it lose.
class _EndEditingTap extends OneSequenceGestureRecognizer {
  _EndEditingTap({super.debugOwner});

  bool Function(Offset global) blocks = _never;
  VoidCallback onTap = _nothing;

  static bool _never(Offset _) => false;
  static void _nothing() {}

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
  void acceptGesture(int pointer) => onTap();

  @override
  void rejectGesture(int pointer) => stopTrackingPointer(pointer);

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'end editing tap';
}
