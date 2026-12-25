import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../models/link_preview.dart';
import '../services/text_direction_detector.dart';
import 'bubble_stamp.dart';
import 'bubble_style.dart';
import 'link_preview_card.dart';
import 'linkified_text.dart';
import 'open_link_dialog.dart';
import 'reply_preview.dart';
import 'sender_name_label.dart';

/// Status of an outgoing message (matches the design's Bubble).
enum BubbleStatus { pending, sent, delivered, read }

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.text,
    required this.time,
    required this.mine,
    this.status,
    this.replyWho,
    this.replyText,
    this.tail = true,
    this.senderLabel,
    this.senderColor,
    this.highlight,
    this.onOpenLink,
    this.onTapReply,
    this.linkPreview,
  });

  final String text;
  final String time;
  final bool mine;
  final BubbleStatus? status;
  final String? replyWho;
  final String? replyText;
  final bool tail;
  final String? senderLabel;

  /// Color for [senderLabel] (group threads give each member their own). Falls
  /// back to the accent when null.
  final Color? senderColor;

  /// When non-empty, occurrences of this substring in [text] are highlighted
  /// (case-insensitive) — used to mark the matched term in search results.
  final String? highlight;

  /// Called with the address of a tapped link. Null → ask the user, then open it
  /// in the browser ([confirmAndOpenLink]).
  final ValueChanged<String>? onOpenLink;

  /// Called when the quoted reply preview inside the bubble is tapped (the thread
  /// uses it to scroll to the original message). Null → the preview isn't
  /// tappable.
  final VoidCallback? onTapReply;

  /// Card for a link in [text] (title / description / thumbnail), shown above the
  /// text. Tapping it opens the link the same way tapping the link text does.
  final LinkPreview? linkPreview;

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final bg = mine ? t.bubbleOut : t.bubbleIn;
    final fg = mine ? t.bubbleOutText : t.text;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (senderLabel != null && !mine)
            SenderNameLabel(
              label: senderLabel!,
              color: senderColor ?? t.accent,
            ),
          Container(
            constraints: BoxConstraints(maxWidth: BubbleStyle.maxWidth(context)),
            padding: BubbleStyle.padding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BubbleStyle.radius(mine: mine, tail: tail),
              border: mine ? null : Border.all(color: t.bubbleInBorder),
            ),
            // As wide as the widest of quote, text and time, so the time can
            // sit at the right edge.
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (replyWho != null && replyText != null)
                    ReplyPreview(
                      who: replyWho!,
                      text: replyText!,
                      t: t,
                      onTap: onTapReply,
                    ),
                  _bubbleContent(context, fg),
                  Align(
                    alignment: Alignment.centerRight,
                    child: BubbleStamp(time: time, mine: mine, status: status),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The preview card (when there is one) stacked above the message text.
  Widget _bubbleContent(BuildContext context, Color fg) {
    final preview = linkPreview;
    final text = _buildText(context, fg);
    if (preview == null) return text;
    final open = onOpenLink ?? (url) => confirmAndOpenLink(context, url);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinkPreviewCard(
          preview: preview,
          color: fg,
          onTap: () => open(preview.url),
        ),
        text,
      ],
    );
  }

  /// The bubble body. Normally the text with its web links tappable; when
  /// [highlight] is set (search results), the matched (case-insensitive) runs
  /// are drawn on an amber highlight + bold so the search term stands out on
  /// either bubble colour — and links are left alone there, since a tap on a
  /// search result jumps to the message instead.
  Widget _buildText(BuildContext context, Color fg) {
    final base = TextStyle(fontSize: 16, color: fg, height: 1.5);
    final q = highlight;
    if (q == null || q.isEmpty) {
      return LinkifiedText(
        text: text,
        style: base,
        onOpenLink: onOpenLink ?? (url) => confirmAndOpenLink(context, url),
      );
    }
    final lcText = text.toLowerCase();
    final lcQ = q.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final idx = lcText.indexOf(lcQ, start);
      if (idx < 0) {
        if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) spans.add(TextSpan(text: text.substring(start, idx)));
      spans.add(TextSpan(
        text: text.substring(idx, idx + q.length),
        style: const TextStyle(
          backgroundColor: Color(0x80FFD54F),
          fontWeight: FontWeight.bold,
        ),
      ));
      start = idx + q.length;
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      textDirection: TextDirectionDetector.detect(text),
    );
  }
}
