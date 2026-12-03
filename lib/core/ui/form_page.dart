import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'confirm_dialog.dart';
import 'first_tap_ends_editing.dart';
import 'floating_action_scaffold.dart';
import 'icon_action_button.dart';
import 'snack.dart';
import 'tokens.dart';

/// Lets fields that are not plain form inputs flag the page as edited.
class FormPageController {
  VoidCallback? _onDirty;
  bool _dirty = false;

  /// Whether anything was edited since the page opened (false = pristine).
  bool get dirty => _dirty;

  /// Marks the page as having unsaved changes.
  void markDirty() {
    _dirty = true;
    _onDirty?.call();
  }
}

/// A full-screen form: app bar, scrolling fields and a floating icon-only
/// Save at the handedness position, with no bar under it (owner, round 7),
/// or a custom bottom bar (see [actions]). Save hides while the keyboard
/// is open; text fields end editing with their keyboard action (Next moves
/// on, Done unfocuses) or with a tap outside the field. While a field is
/// being edited with the soft keyboard showing, the first tap on the rest of
/// the form only ends the editing ([FirstTapEndsEditing]); Save, the custom
/// actions and Back act at once.
///
/// All [children] stay mounted (`SingleChildScrollView` + `Column`, never a
/// lazy list) so one validation pass covers every field. Tapping Save
/// validates the whole form, then awaits [onSave] with the button disabled;
/// the saving flag is always reset, and an `Exception` shows a localized
/// snackbar. [onSave] navigates itself on success.
class FormPage extends StatefulWidget {
  /// Creates the form scaffold.
  const FormPage({
    required this.title,
    required this.onSave,
    required this.children,
    this.guardDiscard = false,
    this.controller,
    this.actions,
    this.onInvalid,
    this.centered = false,
    super.key,
  });

  /// App bar title.
  final String title;

  /// Persists the form; runs only when validation passes.
  final Future<void> Function() onSave;

  /// Centers the [children] vertically when they are shorter than the page
  /// (a running guided brew); longer ones scroll as usual.
  final bool centered;

  /// The fields, stacked with `Spacing.m` between them.
  final List<Widget> children;

  /// Ask before leaving with unsaved edits (tracked via `Form.onChanged`).
  final bool guardDiscard;

  /// Optional handle to flag edits made outside text fields.
  final FormPageController? controller;

  /// Replaces the bottom Save area (e.g. the brew timer bar).
  ///
  /// Null keeps the floating Save, hidden while the keyboard is open.
  /// A custom area stays above the keyboard and must hide its own Save
  /// there (`viewInsets.bottom > 0`). `save` is null while saving and runs
  /// the same validate, saving and error path as that button.
  final Widget Function(BuildContext context, VoidCallback? save)? actions;

  /// Called when Save finds an invalid field, before returning (e.g. to open
  /// a collapsed section that holds it).
  final VoidCallback? onInvalid;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final _formKey = GlobalKey<FormState>();

  /// Unfocuses a text field when a tap outside every text field ends.
  final _unfocusOnTapUpOutside = CallbackAction<EditableTextTapUpOutsideIntent>(
    onInvoke: (intent) {
      intent.focusNode.unfocus();
      return null;
    },
  );
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // A parent may flag edits before this page mounts (e.g. a scan prefill).
    _dirty = widget.guardDiscard && (widget.controller?.dirty ?? false);
    widget.controller?._onDirty = _markDirty;
  }

  @override
  void didUpdateWidget(FormPage old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?._onDirty = null;
      widget.controller?._onDirty = _markDirty;
    }
  }

  @override
  void dispose() {
    widget.controller?._onDirty = null;
    super.dispose();
  }

  void _markDirty() {
    widget.controller?._dirty = true;
    if (widget.guardDiscard && !_dirty && mounted) {
      setState(() => _dirty = true);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      widget.onInvalid?.call();
      return;
    }
    final message = context.l10n.commonSaveError;
    final messenger = ScaffoldMessenger.of(context);
    final wasDirty = _dirty;
    setState(() {
      _saving = true;
      _dirty = false; // so onSave can pop without the discard prompt
    });
    var done = false;
    try {
      await widget.onSave();
      done = true;
    } on Exception {
      if (mounted) {
        snackOn(messenger, message);
      }
    } finally {
      // Any failure (also an Error) restores the guard and re-enables Save.
      if (mounted) {
        setState(() {
          _saving = false;
          if (!done) _dirty = wasDirty;
        });
      }
    }
  }

  Future<void> _confirmDiscard() async {
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final discard = await showConfirmDialog(
      context: context,
      title: l10n.commonDiscardTitle,
      confirmLabel: l10n.commonDiscard,
      cancelLabel: l10n.commonKeepEditing,
    );
    if (discard && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final floatingSave = widget.actions == null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: FloatingActionScaffold(
        appBar: AppBar(title: Text(widget.title)),
        // While a field has focus and the soft keyboard shows, the first tap
        // on the body only ends the editing (FirstTapEndsEditing): the tapped
        // control does not act. A tap outside the field group anywhere else
        // (Save, the timer bar, Back), or on the body with the keyboard
        // hidden, ends it on PointerUp, before that control acts in the same
        // tap. Unfocusing first also stops a closing sheet or dialog from
        // refocusing the last field and reopening the keyboard.
        body: Actions(
          actions: {EditableTextTapUpOutsideIntent: _unfocusOnTapUpOutside},
          child: Form(
            key: _formKey,
            onChanged: _markDirty,
            child: FirstTapEndsEditing(
              child: LayoutBuilder(
                builder: (context, box) {
                  final padding = floatingSave
                      ? EdgeInsets.fromLTRB(
                          Spacing.m,
                          Spacing.m,
                          Spacing.m,
                          FloatingActionScaffold.clearance(context),
                        )
                      : const EdgeInsets.all(Spacing.m);
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    // The floating Save never covers the last field.
                    padding: padding,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: widget.centered
                            ? math.max(0, box.maxHeight - padding.vertical)
                            : 0,
                      ),
                      child: Column(
                        mainAxisAlignment: widget.centered
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: Spacing.m,
                        children: widget.children,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        // Save hides while the keyboard is open; Done, Back or a tap outside
        // the fields closes the keyboard and brings it back.
        action: floatingSave
            ? IconFab.save(onPressed: _saving ? null : _save)
            : null,
        // Custom [actions] (the brew timer) stay, padded by the inset because
        // Scaffold never lifts the bottom bar; they hide their own Save. The
        // body is sized by max(bar height, inset): no double resize.
        bottomNavigationBar: floatingSave
            ? null
            // Its buttons (the brew timer) act on the first tap and end the
            // editing (owner, round 6).
            : Padding(
                padding: EdgeInsets.only(bottom: keyboard),
                child: widget.actions!(context, _saving ? null : _save),
              ),
      ),
    );
  }
}
