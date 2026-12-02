import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../community/presentation/report_sheet.dart';
import '../data/messaging_models.dart';
import '../data/messaging_repository.dart';

const _maxChatBytes = 8 * 1024 * 1024;
const _imageExts = {'jpg', 'jpeg', 'png'};

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  static const _page = 50;

  final _input = TextEditingController();
  final List<ChatMessage> _messages = [];
  late final SupabaseClient _client;
  late final MessagingRepository _repo;
  RealtimeChannel? _channel;
  bool _loading = true;
  bool _sending = false;
  bool _hasMore = false;
  String? _error;

  String get _cid => widget.conversationId;
  String get _me => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _client = ref.read(supabaseClientProvider);
    _repo = ref.read(messagingRepositoryProvider);
    _load();
    _channel = _client
        .channel('chat-$_cid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'connect_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: _cid,
          ),
          callback: (payload) {
            if (!mounted) return;
            _addIfNew(ChatMessage.fromMap(payload.newRecord));
            _markRead();
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) _client.removeChannel(ch);
    _input.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _addIfNew(ChatMessage m) {
    if (_messages.any((x) => x.id == m.id)) return;
    setState(() => _messages.add(m));
  }

  Future<void> _load() async {
    try {
      final list = await _repo.messages(_cid, limit: _page);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _hasMore = list.length >= _page;
        _loading = false;
        _error = null;
      });
      _markRead();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  Future<void> _loadEarlier() async {
    if (_messages.isEmpty) return;
    try {
      final older = await _repo.messages(_cid,
          limit: _page, before: _messages.first.createdAt);
      if (!mounted) return;
      setState(() {
        _messages.insertAll(0, older);
        _hasMore = older.length >= _page;
      });
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    }
  }

  Future<void> _markRead() async {
    try {
      await _repo.markRead(_cid);
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {}
  }

  Future<void> _sendText() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final m = await _repo.sendMessage(_cid, body: text);
      _input.clear();
      _addIfNew(m);
      ref.invalidate(conversationsProvider);
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf', 'doc', 'docx', 'ppt', 'pptx'],
      withData: false,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.single;
    if (f.path == null) return;
    if (f.size > _maxChatBytes) {
      _toast('That file is larger than 8 MB.');
      return;
    }
    setState(() => _sending = true);
    try {
      final path = await _repo.uploadAttachment(_cid, f.path!, f.name);
      final isImage = _imageExts.contains((f.extension ?? '').toLowerCase());
      final m = await _repo.sendMessage(
        _cid,
        body: _input.text,
        attachmentPath: path,
        attachmentName: f.name,
        attachmentType: isImage ? 'image' : 'file',
        attachmentSize: f.size,
      );
      _input.clear();
      _addIfNew(m);
      ref.invalidate(conversationsProvider);
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _menu(String action, ConversationSummary? conv) async {
    try {
      switch (action) {
        case 'members':
          final members = await ref.read(chatMembersProvider(_cid).future);
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('${members.length} members'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final m in members)
                      ListTile(
                        dense: true,
                        title: Text(m.name),
                        trailing: m.role == 'admin' ? const Text('Admin') : null,
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close')),
              ],
            ),
          );
        case 'leave':
          await _repo.leave(_cid);
          ref.invalidate(conversationsProvider);
          if (mounted) context.pop();
        case 'block':
          if (conv?.otherUserId == null) return;
          await _repo.setBlocked(conv!.otherUserId!, true);
          ref.invalidate(conversationsProvider);
          if (mounted) {
            _toast('Student blocked.');
            context.pop();
          }
        case 'report':
          if (conv?.otherUserId == null) return;
          await showReportSheet(context, ref,
              type: 'user', targetId: conv!.otherUserId!);
      }
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final conv = ref
        .watch(conversationsProvider)
        .valueOrNull
        ?.where((c) => c.id == _cid)
        .firstOrNull;
    final members = conv?.isGroup == true
        ? ref.watch(chatMembersProvider(_cid)).valueOrNull
        : null;
    final names = {for (final m in members ?? const <ChatMember>[]) m.userId: m.name};
    final list = _messages.reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(conv?.title ?? 'Chat',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            if (conv?.isGroup == true)
              Text('${conv!.memberCount} members',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => _menu(v, conv),
            itemBuilder: (_) => conv?.isGroup == true
                ? const [
                    PopupMenuItem(value: 'members', child: Text('Members')),
                    PopupMenuItem(value: 'leave', child: Text('Leave group')),
                  ]
                : const [
                    PopupMenuItem(value: 'report', child: Text('Report student')),
                    PopupMenuItem(value: 'block', child: Text('Block student')),
                  ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : list.isEmpty
                        ? const Center(
                            child: Text('Say hello 👋',
                                style: TextStyle(color: AppColors.textSecondary)),
                          )
                        : ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                            itemCount: list.length + (_hasMore ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i == list.length) {
                                return TextButton(
                                  onPressed: _loadEarlier,
                                  child: const Text('Load earlier messages'),
                                );
                              }
                              final m = list[i];
                              return _Bubble(
                                message: m,
                                mine: m.senderId == _me,
                                senderName: conv?.isGroup == true
                                    ? names[m.senderId]
                                    : null,
                              );
                            },
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Attach a photo or file',
                    onPressed: _sending ? null : _sendFile,
                    icon: const Icon(Icons.attach_file_rounded,
                        color: AppColors.textSecondary),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _sending
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        )
                      : IconButton.filled(
                          style: IconButton.styleFrom(
                              backgroundColor: AppColors.primary),
                          onPressed: _sendText,
                          icon: const Icon(Icons.send_rounded, size: 20),
                        ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({required this.message, required this.mine, this.senderName});

  final ChatMessage message;
  final bool mine;
  final String? senderName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = message;
    final fg = mine ? Colors.white : AppColors.textPrimary;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          boxShadow: const [
            BoxShadow(color: AppColors.shadow, blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (senderName != null && !mine)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(senderName!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary)),
              ),
            if (m.hasImage) _ImageAttachment(path: m.attachmentPath!),
            if (m.hasFile) _FileAttachment(message: m, mine: mine),
            if (m.body != null && m.body!.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: m.attachmentPath != null ? 6 : 0),
                child: Text(m.body!,
                    style: TextStyle(color: fg, fontSize: 15, height: 1.3)),
              ),
            const SizedBox(height: 3),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                formatTime(TimeOfDay.fromDateTime(m.createdAt)),
                style: TextStyle(
                    fontSize: 10.5,
                    color: mine ? const Color(0xB3FFFFFF) : AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageAttachment extends ConsumerWidget {
  const _ImageAttachment({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(attachmentUrlProvider(path));
    return url.when(
      loading: () => const SizedBox(
        width: 200,
        height: 140,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, __) => const Text('Image unavailable'),
      data: (u) => GestureDetector(
        onTap: () => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            u,
            width: 220,
            fit: BoxFit.cover,
            cacheWidth: 500,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 200,
              height: 80,
              child: Center(child: Text('Image unavailable')),
            ),
          ),
        ),
      ),
    );
  }
}

class _FileAttachment extends ConsumerWidget {
  const _FileAttachment({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = mine ? Colors.white : AppColors.primaryDark;
    return InkWell(
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          final url = await ref.read(attachmentUrlProvider(message.attachmentPath!).future);
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.insert_drive_file_rounded, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              message.attachmentName ?? 'File',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );
  }
}
