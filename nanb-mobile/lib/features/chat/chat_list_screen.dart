import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/design_tokens.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/split_view/split_view_scope.dart';
import '../../app/widgets/app_sheet.dart';
import 'camera_share_action.dart';
import 'conversations_notifier.dart';
import 'models/chat_list_filter.dart';
import 'models/conversation.dart';
import 'push_optin_prompt.dart';
import 'services/camera_capture.dart';
import 'services/chat_list_connector.dart';
import 'services/chat_list_view.dart';
import 'widgets/catchup_indicator.dart';
import 'widgets/chat_list/archived_entry.dart';
import 'widgets/chat_list/call_overlay_rationale_dialog.dart';
import 'widgets/chat_list/chat_filter_chips.dart';
import 'widgets/chat_list/chat_list_empty_state.dart';
import 'widgets/chat_list/chat_list_header.dart';
import 'widgets/chat_list/chat_list_notice.dart';
import 'widgets/chat_list/chat_list_row.dart';
import 'widgets/chat_list/chat_search_field.dart';
import 'widgets/chat_list/confirm_delete_conversation_dialog.dart';
import 'widgets/chat_list/confirm_reset_local_data_dialog.dart';
import 'widgets/chat_list/connection_status_strip.dart';
import 'widgets/chat_list/conversation_actions_sheet.dart';
import 'widgets/chat_list/degraded_database_banner.dart';
import 'widgets/chat_list/encryption_footer.dart';
import 'widgets/chat_list_loading.dart';
import 'widgets/connection_banner.dart';
import 'widgets/new_chat_or_group_sheet.dart';

/// The chat list: header, search, filters and the conversations, backed by
/// `ConversationsNotifier`.
class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  ConversationsNotifier? _connectedNotifier;
  ChatListConnector? _connector;
  final _searchCtrl = TextEditingController();
  ChatListFilter _filter = ChatListFilter.all;

  /// When true the list shows ONLY archived conversations.
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    // One-time push opt-in prompt, after the first frame so a dialog has a
    // Navigator; self-gates on the pref so it only appears once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      maybeShowPushOptIn(context, ref);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _connector?.dispose();
    super.dispose();
  }

  /// Connects (idempotently) on the current notifier, and re-connects if the
  /// provider is rebuilt with a *new* instance. That rebuild happens when the
  /// saved server URL finishes loading and changes `apiBaseUrlProvider` —
  /// which is the normal case for a custom server (e.g. a physical device on a
  /// LAN). A one-shot connect in `initState` would bind to the pre-load
  /// notifier, which then gets disposed by the rebuild, leaving the live
  /// instance never connected (stuck "Connecting…"). Watching for the instance
  /// swap in `build` fixes that. A failed connect is retried by
  /// [ChatListConnector].
  void _ensureConnected(ConversationsNotifier notifier) {
    if (identical(notifier, _connectedNotifier)) return;
    _connectedNotifier = notifier;
    _connector?.dispose();
    final connector = ChatListConnector(
      connect: notifier.connect,
      loaded: () => notifier.hydrated,
      onConnected: () async {
        // Disappearing-messages sweep — drops messages older than the user's
        // TTL preference. Cheap when nothing qualifies.
        final ttl =
            ref.read(appPreferencesProvider).value.disappearingDefault.ttl;
        await notifier.runDisappearingSweep(ttl);
        if (mounted) await _maybePromptCallOverlay();
      },
    )..addListener(() {
        if (mounted) setState(() {});
      });
    _connector = connector;
    Future.microtask(connector.start);
  }

  /// Shows the call-overlay permission rationale at most once per device.
  Future<void> _maybePromptCallOverlay() async {
    final gate = ref.read(overlayPermissionGateProvider);
    if (!await gate.needsPrompt()) return;
    await gate.markPrompted();
    if (!mounted) return;
    if (await askToAllowCallOverlay(context)) await gate.openSettings();
  }

  /// Deletion is device-local only unless an admin disbands a group — see
  /// `ConversationsNotifier.deleteConversation`.
  Future<void> _confirmDelete(Conversation c) async {
    if (!await confirmDeleteConversation(context, c) || !mounted) return;
    final notifier = ref.read(conversationsProvider);
    if (c.isSelfGroupAdmin && await notifier.disbandGroup(c.id)) return;
    await notifier.deleteConversationEverywhere(c.id);
  }

  Future<void> _confirmResetLocalDb() async {
    if (!await confirmResetLocalData(context) || !mounted) return;
    await ref.read(conversationsProvider).recoverDegradedDatabase();
  }

  void _showNewChatSheet() {
    showAppSheet<void>(
      context,
      builder: (_) => const NewChatOrGroupSheet(),
    );
  }

  Widget _list(
    ConversationsNotifier notifier,
    List<Conversation> convos,
    List<Conversation> visible,
  ) {
    if (convos.isEmpty) {
      return notifier.hydrated
          ? ChatListEmptyState(notifier: notifier)
          : ChatListLoading(
              failed: _connector?.failed ?? false,
              onRetry: () => _connector?.retry(),
            );
    }
    if (visible.isEmpty) {
      final query = _searchCtrl.text;
      if (query.trim().isNotEmpty) {
        return ChatListNotice('No conversations match "$query"');
      }
      if (_showArchived) {
        return const ChatListNotice('No archived conversations');
      }
      return ChatListNotice(switch (_filter) {
        ChatListFilter.all => 'No conversations',
        ChatListFilter.unread => 'No unread chats',
        ChatListFilter.groups => 'No group chats',
      });
    }
    final selectedId = SplitViewScope.selectedIdOf(context);
    return ListView.builder(
      // One extra item: the encryption footer.
      itemCount: visible.length + 1,
      itemBuilder: (context, i) {
        if (i == visible.length) return const EncryptionFooter();
        final c = visible[i];
        return ChatListRow(
          conversation: c,
          name: notifier.displayNameFor(c),
          avatar: notifier.peerAvatarDescriptor(c),
          selected: c.id == selectedId,
          onTap: () => SplitViewScope.openConversation(context, c.id),
          onLongPress: () => showConversationActions(
            context,
            conversation: c,
            notifier: ref.read(conversationsProvider),
            onDelete: () => _confirmDelete(c),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DesignTokens.of(context);
    final notifier = ref.watch(conversationsProvider);
    _ensureConnected(notifier);
    // Unsorted: [visibleConversations] re-sorts from scratch anyway.
    final convos = notifier.conversationsUnsorted;
    final visible = visibleConversations(
      convos,
      archived: _showArchived,
      // The chips belong to the main list; the Archived folder shows all.
      filter: _showArchived ? ChatListFilter.all : _filter,
      query: _searchCtrl.text,
    );
    final active = convos.where((c) => !c.blocked);
    final archivedCount = active.where((c) => c.archived).length;
    final unreadChats =
        active.where((c) => !c.archived && c.unreadCount > 0).length;
    final torSelected = kBuiltInTorEnabled &&
        ref.watch(appPreferencesProvider).value.builtInTorEnabled;
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            ChatListHeader(
              onOverflow: () => context.push(Routes.settings),
              onNewChat: _showNewChatSheet,
              onCamera: ref.watch(cameraCaptureProvider).isSupported
                  ? () => captureAndShare(context, ref)
                  : null,
              onBackFromArchived: _showArchived
                  ? () => setState(() => _showArchived = false)
                  : null,
            ),
            ChatSearchField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
            ),
            if (!_showArchived)
              Align(
                alignment: Alignment.centerLeft,
                child: ChatFilterChips(
                  selected: _filter,
                  unreadChats: unreadChats,
                  onSelected: (filter) => setState(() => _filter = filter),
                ),
              ),
            const ConnectionBanner(),
            ConnectionStatusStrip(
              state: notifier.connectionState,
              // Only when traffic is genuinely on the onion path: the engine
              // has bootstrapped (fail-closed until then).
              onion: torSelected &&
                  ref.watch(torControllerProvider).isConnected,
              torSelected: torSelected,
            ),
            if (notifier.databaseDegradedToMemory)
              DegradedDatabaseBanner(onReset: _confirmResetLocalDb),
            if (!_showArchived &&
                _searchCtrl.text.isEmpty &&
                archivedCount > 0)
              ArchivedEntry(
                count: archivedCount,
                onTap: () => setState(() => _showArchived = true),
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _list(notifier, convos, visible)),
                  // Covers the window where connecting has finished but the
                  // backlog is still draining and the list is about to move.
                  // Gated on [catchupBacklog], NOT on `!catchupSettled` alone:
                  // the flag is re-armed on every connect, so keying on it
                  // alone veiled every cold start that fetched nothing.
                  if (!notifier.catchupSettled &&
                      notifier.catchupBacklog > 0 &&
                      convos.isNotEmpty)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: CatchupIndicator(t: t),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
