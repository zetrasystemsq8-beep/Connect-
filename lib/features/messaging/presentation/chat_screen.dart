import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/user_avatar.dart';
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
      backgroundColor: const Color(0xFFEDF3EF),
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          ScreenHero(
            compact: true,
            titleSize: 20,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              HeroAction(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 10),
              conv?.isGroup == true
                  ? Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(gradient: Accent.purple.gradient, borderRadius: BorderRadius.circular(15)),
                      child: const Icon(Icons.groups_rounded, color: Colors.white),
                    )
                  : UserAvatar(name: conv?.title ?? 'Chat', path: conv?.otherAvatar, radius: 22),
            ]),
            title: conv?.title ?? 'Chat',
            subtitle: conv?.isGroup == true ? '${conv!.memberCount} members' : 'Private chat',
            actions: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: PopupMenuButton<String>(
                  onSelected: (v) => _menu(v, conv),
                  icon: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0x29FFFFFF),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x33FFFFFF)),
                    ),
                    child: const Icon(Icons.more_vert_rounded, color: Colors.white),
                  ),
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
              ),
            ],
          ),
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
                        ? Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                width: 84,
                                height: 84,
                                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.heroGradient),
                                child: const Icon(Icons.waving_hand_rounded, color: Colors.white, size: 38),
                              ),
                              const SizedBox(height: 14),
                              const Text('Say hello', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              const Text('Your messages are private to this chat.',
                                  style: TextStyle(color: AppColors.textSecondary)),
                            ]),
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
                              final older = i + 1 < list.length ? list[i + 1] : null;
                              final newDay = older == null ||
                                  older.createdAt.year != m.createdAt.year ||
                                  older.createdAt.month != m.createdAt.month ||
                                  older.createdAt.day != m.createdAt.day;
                              final bubble = _Bubble(
                                message: m,
                                mine: m.senderId == _me,
                                senderName: conv?.isGroup == true
                                    ? names[m.senderId]
                                    : null,
                              );
                              if (!newDay) return bubble;
                              return Column(children: [_DayChip(date: m.createdAt), bubble]);
                            },
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x14101828), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _sending ? null : _sendFile,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(color: AppColors.surfaceGreen, shape: BoxShape.circle),
                      child: const Icon(Icons.add_rounded, color: AppColors.primary, size: 26),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Message',
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surfaceAlt,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: AppColors.primary, width: 1.4)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _sending
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            _sendText();
                          },
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.buttonGradient),
                      child: _sending
                          ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : const Icon(Icons.send_rounded, color: Colors.white, size: 21),
                    ),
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

class _DayChip extends StatelessWidget {
  const _DayChip({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    final label = diff == 0 ? 'Today' : (diff == 1 ? 'Yesterday' : formatDate(date));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: const Color(0x14101828), borderRadius: BorderRadius.circular(20)),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        ),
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          gradient: mine ? AppColors.buttonGradient : null,
          color: mine ? null : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(mine ? 20 : 5),
            bottomRight: Radius.circular(mine ? 5 : 20),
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
