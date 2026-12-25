import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/design_tokens.dart';
import '../../../app/widgets/app_icon.dart';
import '../../../core/platform/clipboard_image_reader.dart';
import '../../../core/platform/web_paste_listener.dart';
import '../services/image_mime_sniffer.dart';
import '../services/surrogate_safe_selection_formatter.dart';
import '../services/text_direction_detector.dart';
import 'composer_attach_button.dart';
import 'composer_send_button.dart';
import 'composer_view_once_toggle.dart';

/// Ctrl/Cmd+V inside the composer: image first, text as the fallback.
class _PasteImageOrTextIntent extends Intent {
  const _PasteImageOrTextIntent();
}

/// Translated from the design's `Composer`. Attach + text + emoji + send pill.
/// The send pill flips to a mic when the text field is empty AND `onMic` is
/// provided.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.onSend,
    this.onAttach,
    this.onMic,
    this.onEmoji,
    this.emojiOpen = false,
    this.focusNode,
    this.placeholder = 'Message...',
    this.viewOnce = false,
    this.onToggleViewOnce,
    this.onPasteImage,
    this.readClipboardImageOverride,
  });

  final TextEditingController controller;
  final VoidCallback onSend;

  /// Tapped when the user wants to attach a photo / video / file. When null
  /// the attach button is disabled — used during in-flight uploads.
  final VoidCallback? onAttach;

  /// Tapped when the user wants to record a voice note. When non-null and
  /// the text field is empty, the send pill renders as a mic icon.
  final VoidCallback? onMic;

  /// Toggles the inline emoji panel (owned by the host so the text field stays
  /// visible above it). Null disables the emoji button.
  final VoidCallback? onEmoji;

  /// Whether the emoji panel is currently open — flips the emoji button to a
  /// keyboard icon so tapping it again returns to the keyboard.
  final bool emojiOpen;

  /// Focus node for the text field, owned by the host so it can hide the emoji
  /// panel when the keyboard is summoned.
  final FocusNode? focusNode;

  final String placeholder;

  /// Whether the next message goes out "view once".
  final bool viewOnce;

  /// Flips [viewOnce]. Null hides the button (groups).
  final VoidCallback? onToggleViewOnce;

  /// Called with an image the user pasted (clipboard, browser paste event, or
  /// the Android keyboard's image insertion). Null disables image paste.
  final void Function(Uint8List bytes, String mime)? onPasteImage;

  /// Test seam: replaces the native clipboard image read.
  final Future<Uint8List?> Function()? readClipboardImageOverride;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  void Function()? _disposeWebPaste;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _disposeWebPaste = listenForPastedImages((bytes, mime) {
      // The browser paste event is page-wide; only act while typing here.
      if (widget.focusNode?.hasFocus ?? true) widget.onPasteImage?.call(bytes, mime);
    });
  }

  /// Hands the clipboard's image to the host. False when there isn't one (or
  /// image paste is off), so the caller can fall back to a text paste.
  Future<bool> _pasteClipboardImage() async {
    final onPaste = widget.onPasteImage;
    if (onPaste == null) return false;
    final bytes =
        await (widget.readClipboardImageOverride ?? readClipboardImage)();
    if (bytes == null) return false;
    onPaste(bytes, sniffImageMime(bytes) ?? 'image/png');
    return true;
  }

  Future<void> _pasteImageOrText() async {
    // Grab the focused field's context before the await.
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (await _pasteClipboardImage()) return;
    // ignore: use_build_context_synchronously
    if (ctx != null && ctx.mounted) {
      Actions.maybeInvoke(
        ctx,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
    }
  }

  /// Long-press menu: Paste tries an image first (so an image-only clipboard
  /// still pastes), then behaves as the normal text paste.
  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final items = <ContextMenuButtonItem>[
      for (final i in state.contextMenuButtonItems)
        if (i.type != ContextMenuButtonType.paste) i,
    ];
    items.add(ContextMenuButtonItem(
      type: ContextMenuButtonType.paste,
      onPressed: () async {
        state.hideToolbar();
        if (!await _pasteClipboardImage()) {
          state.pasteText(SelectionChangedCause.toolbar);
        }
      },
    ));
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: items,
    );
  }

  /// Android keyboards (Gboard clipboard / stickers) insert images directly.
  Future<void> _onKeyboardContent(KeyboardInsertedContent content) async {
    final bytes = content.data;
    if (bytes == null || bytes.isEmpty) return;
    widget.onPasteImage?.call(bytes, sniffImageMime(bytes) ?? content.mimeType);
  }

  int _prevCaret = 0;

  void _onChanged() {
    final fixed = SurrogateSafeSelection.fix(
        widget.controller.value, _prevCaret);
    if (fixed != null) {
      widget.controller.value = fixed;
      return;
    }
    _prevCaret = widget.controller.selection.baseOffset;
    if (mounted) setState(() {});
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!kIsWeb) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (widget.controller.value.composing.isValid &&
        !widget.controller.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && widget.controller.text.trim().isNotEmpty) {
      widget.onSend();
    }
    // Swallow Enter (down/repeat/up) so no newline is inserted.
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _disposeWebPaste?.call();
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final hasText = widget.controller.text.trim().isNotEmpty;
    final showSend = hasText || widget.onMic == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: BoxDecoration(
        color: t.bg,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Row(
        // Keep attach + send anchored to the bottom as the field grows taller.
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: ComposerAttachButton(onPressed: widget.onAttach),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.only(left: 16, right: 4),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                // Emoji button sits beside the last line as the field grows.
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    // Web/desktop keyboards: Enter sends, Shift+Enter inserts a
                    // newline. Skipped while an IME composition is active so
                    // confirming a candidate doesn't send. Touch keyboards keep
                    // the newline key.
                    child: Shortcuts(
                      shortcuts: widget.onPasteImage == null || kIsWeb
                          ? const <ShortcutActivator, Intent>{}
                          : const <ShortcutActivator, Intent>{
                              SingleActivator(LogicalKeyboardKey.keyV,
                                  control: true): _PasteImageOrTextIntent(),
                              SingleActivator(LogicalKeyboardKey.keyV,
                                  meta: true): _PasteImageOrTextIntent(),
                            },
                      child: Actions(
                        actions: <Type, Action<Intent>>{
                          _PasteImageOrTextIntent:
                              CallbackAction<_PasteImageOrTextIntent>(
                            onInvoke: (_) {
                              _pasteImageOrText();
                              return null;
                            },
                          ),
                        },
                        child: Focus(
                      onKeyEvent: _onKey,
                      child: TextField(
                      controller: widget.controller,
                      textDirection: TextDirectionDetector.detect(
                          widget.controller.text),
                      contextMenuBuilder:
                          widget.onPasteImage == null || kIsWeb
                              ? null
                              : _contextMenu,
                      contentInsertionConfiguration:
                          widget.onPasteImage == null
                          ? null
                              : ContentInsertionConfiguration(
                                  allowedMimeTypes: const [
                                    'image/png',
                                    'image/jpeg',
                                    'image/gif',
                                    'image/webp',
                                  ],
                                  onContentInserted: _onKeyboardContent,
                                ),
                      focusNode: widget.focusNode,
                      // Multiline: the keyboard shows a return/newline key
                      // (instead of a "Done" checkmark) and the field grows with
                      // the text up to [maxLines] before scrolling internally.
                      // Sending stays on the send button, so Enter inserts a
                      // newline rather than submitting.
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 6,
                      style: TextStyle(fontSize: 16, color: t.text),
                      decoration: InputDecoration(
                        hintText: widget.viewOnce
                            ? 'View once message…'
                            : widget.placeholder,
                        hintStyle: TextStyle(color: t.textFaint),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                      ),
                    ),
                    ),
                  ),
                  if (widget.onToggleViewOnce != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: ComposerViewOnceToggle(
                        on: widget.viewOnce,
                        onToggle: widget.onToggleViewOnce!,
                      ),
                    ),
                  GestureDetector(
                    key: const ValueKey('composer-emoji'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onEmoji,
                    child: SizedBox(
                      width: 36,
                      height: 48,
                      child: Center(
                        child: widget.emojiOpen
                            ? Icon(Icons.keyboard_outlined,
                                size: 20, color: t.textMuted)
                            : AppIcon('emoji', size: 20, color: t.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          ComposerSendButton(
            showSend: showSend,
            onPressed: showSend ? widget.onSend : widget.onMic,
          ),
        ],
      ),
    );
  }
}
