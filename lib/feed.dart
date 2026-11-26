import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anjanitek/pdf_view.dart';
import 'package:anjanitek/utils/api_urls.dart';
import 'package:anjanitek/utils/constants.dart' as constants;
import 'package:anjanitek/utils/show_toast.dart';
import 'package:anjanitek/utils/utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

const int _feedPageSize = 15;
const int _maxAttachments = 5;
const int _maxAttachmentBytes = 25 * 1024 * 1024;
const String _feedStorageBucket =
    'gs://anjanitek-communications.firebasestorage.app';
const String _feedStorageHttpBase =
    'https://firebasestorage.googleapis.com/v0/b/anjanitek-communications.firebasestorage.app/o';

const Map<String, ({String contentType, String kind})> _attachmentTypes = {
  'jpg': (contentType: 'image/jpeg', kind: 'image'),
  'jpeg': (contentType: 'image/jpeg', kind: 'image'),
  'png': (contentType: 'image/png', kind: 'image'),
  'webp': (contentType: 'image/webp', kind: 'image'),
  'gif': (contentType: 'image/gif', kind: 'image'),
  'mp4': (contentType: 'video/mp4', kind: 'video'),
  'pdf': (contentType: 'application/pdf', kind: 'document'),
  'doc': (contentType: 'application/msword', kind: 'document'),
  'docx': (
    contentType:
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    kind: 'document'
  ),
  'xls': (contentType: 'application/vnd.ms-excel', kind: 'document'),
  'xlsx': (
    contentType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    kind: 'document'
  ),
  'ppt': (contentType: 'application/vnd.ms-powerpoint', kind: 'document'),
  'pptx': (
    contentType:
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    kind: 'document'
  ),
};

Map<String, dynamic> _decodeFeedResponse(Response response) {
  final decoded = jsonDecode(utf8.decode(response.bodyBytes));
  return Map<String, dynamic>.from(decoded as Map);
}

String _attachmentUrl(String storagePath) {
  return '$_feedStorageHttpBase/${Uri.encodeComponent(storagePath)}?alt=media';
}

String _extensionFromName(String value) {
  final segments = value.trim().toLowerCase().split('.');
  return segments.length > 1 ? segments.last : '';
}

String _basename(String path) {
  return path.split(Platform.pathSeparator).last.split('/').last;
}

String _withoutExtension(String fileName) {
  final index = fileName.lastIndexOf('.');
  return index <= 0 ? fileName : fileName.substring(0, index);
}

String _randomStorageName(String extension) {
  const chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final random = Random.secure();
  final name =
      List.generate(18, (_) => chars[random.nextInt(chars.length)]).join();
  return '$name.$extension';
}

String _draftFolderId() {
  return '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(99999999)}';
}

String _formatFileSize(int? value) {
  final bytes = value ?? 0;
  if (bytes <= 0) return 'Attachment';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
  final mb = bytes / (1024 * 1024);
  return '${mb >= 10 ? mb.toStringAsFixed(0) : mb.toStringAsFixed(1)} MB';
}

IconData _documentIcon(FeedAttachment attachment) {
  final extension = _extensionFromName(attachment.fileName);
  if (extension == 'pdf') return Icons.picture_as_pdf_outlined;
  if (extension == 'xls' || extension == 'xlsx') {
    return Icons.table_chart_outlined;
  }
  if (extension == 'ppt' || extension == 'pptx') {
    return Icons.slideshow_outlined;
  }
  if (extension == 'doc' || extension == 'docx') {
    return Icons.description_outlined;
  }
  return Icons.insert_drive_file_outlined;
}

class FeedAttachment {
  final dynamic id;
  final String storagePath;
  final String fileName;
  final String contentType;
  final int? fileSize;
  final String kind;
  final int sortOrder;
  final bool legacy;

  const FeedAttachment({
    required this.id,
    required this.storagePath,
    required this.fileName,
    required this.contentType,
    required this.fileSize,
    required this.kind,
    required this.sortOrder,
    required this.legacy,
  });

  String get url => _attachmentUrl(storagePath);

  factory FeedAttachment.fromJson(Map<String, dynamic> json) {
    return FeedAttachment(
      id: json['id'],
      storagePath: json['storagePath']?.toString() ?? '',
      fileName: json['fileName']?.toString() ?? 'Attachment',
      contentType: json['contentType']?.toString() ?? '',
      fileSize: int.tryParse(json['fileSize']?.toString() ?? ''),
      kind: json['kind']?.toString() ??
          json['attachmentKind']?.toString() ??
          'document',
      sortOrder: int.tryParse(json['sortOrder']?.toString() ?? '') ?? 0,
      legacy: json['legacy'] == true,
    );
  }

  Map<String, dynamic> toCreatePayload() {
    return {
      'storagePath': storagePath,
      'fileName': fileName,
      'contentType': contentType,
      'fileSize': fileSize,
      'kind': kind,
    };
  }

  static List<FeedAttachment> fromLegacyMedia(dynamic media, int feedId) {
    final value = media?.toString().trim() ?? '';
    if (value.isEmpty || value == '-') return const [];

    return value
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty && item != '-')
        .toList()
        .asMap()
        .entries
        .map(
          (entry) => FeedAttachment(
            id: 'legacy-$feedId-${entry.key}',
            storagePath: '${entry.value}.webp',
            fileName: 'Image attachment',
            contentType: 'image/webp',
            fileSize: null,
            kind: 'image',
            sortOrder: -1 + entry.key,
            legacy: true,
          ),
        )
        .toList();
  }
}

class FeedItem {
  final int id;
  final String sender;
  final String name;
  final String role;
  final String sentAt;
  final String? modifiedOn;
  final String message;
  final String media;
  final String category;
  final int authorIsActive;
  bool likedByCurrentUser;
  int reactions;
  final List<FeedAttachment> attachments;

  FeedItem({
    required this.id,
    required this.sender,
    required this.name,
    required this.role,
    required this.sentAt,
    required this.modifiedOn,
    required this.message,
    required this.media,
    required this.category,
    required this.authorIsActive,
    required this.likedByCurrentUser,
    required this.attachments,
    this.reactions = 0,
  });

  factory FeedItem.fromJson(Map<String, dynamic> json) {
    final id = int.tryParse(json['id']?.toString() ?? '') ?? 0;
    final rawAttachments = json['attachments'];
    final parsedAttachments = rawAttachments is List
        ? rawAttachments
            .whereType<Map>()
            .map((item) =>
                FeedAttachment.fromJson(Map<String, dynamic>.from(item)))
            .where((attachment) => attachment.storagePath.isNotEmpty)
            .toList()
        : FeedAttachment.fromLegacyMedia(json['media'], id);

    return FeedItem(
      id: id,
      sender: json['sender']?.toString() ?? '0',
      name: json['name']?.toString() ?? 'Unknown',
      role: json['role']?.toString() ?? 'user',
      sentAt: json['sentAt']?.toString() ?? '0 min',
      modifiedOn: json['modifiedOn']?.toString(),
      message: json['message']?.toString() ?? '',
      media: json['media']?.toString() ?? '-',
      category: json['category']?.toString() ?? 'general',
      authorIsActive: int.tryParse(json['authorIsActive']?.toString() ?? '') ??
          int.tryParse(json['isActive']?.toString() ?? '') ??
          1,
      likedByCurrentUser: json['likedByCurrentUser'] == true ||
          json['likedByCurrentUser'] == 1 ||
          json['likedByCurrentUser'] == '1',
      attachments: parsedAttachments,
      reactions: int.tryParse(json['likeCount']?.toString() ?? '') ??
          int.tryParse(json['reactions']?.toString() ?? '') ??
          0,
    );
  }
}

class FeedReaction {
  final int id;
  final int feedId;
  final String sender;
  final String sentAt;
  final String message;
  final int type;

  FeedReaction({
    required this.id,
    required this.feedId,
    required this.sender,
    required this.sentAt,
    required this.message,
    required this.type,
  });

  factory FeedReaction.fromJson(Map<String, dynamic> json) {
    return FeedReaction(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      feedId: int.tryParse(json['feedId']?.toString() ?? '') ?? 0,
      sender: json['sender']?.toString() ?? '',
      sentAt: json['sentAt']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      type: int.tryParse(json['type']?.toString() ?? '') ?? 0,
    );
  }
}

class _FeedPageResult {
  final List<FeedItem> items;
  final bool hasMore;
  final String? nextCursor;

  const _FeedPageResult({
    this.items = const [],
    this.hasMore = false,
    this.nextCursor,
  });
}

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with WidgetsBindingObserver {
  final List<FeedItem> _feedItems = [];
  final List<FeedReaction> _feedReactions = [];
  final ScrollController _scrollController = ScrollController();
  final Map<String, double> _videoVisibility = {};
  bool _isLoading = false;
  bool _hasMore = true;
  bool _isAppInForeground = true;
  String? _nextCursor;
  String? _activeVideoKey;
  late SharedPreferences prefs;
  String id = '';
  String name = '';
  String sender = '';
  String role = '';
  int isActive = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    getUsers();
    _scrollController.addListener(_onScroll);
  }

  void getUsers() async {
    prefs = await SharedPreferences.getInstance();

    if (prefs.containsKey(constants.name)) {
      setState(() {
        name = prefs.get(constants.name) as String;
        id = prefs.get(constants.id) as String;
        sender = prefs.get(constants.id) as String;
        role = prefs.get(constants.role) as String;
        isActive = prefs.get(constants.isActive) as int;
      });
    }
    _fetchInitialData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isAppInForeground = state == AppLifecycleState.resumed;
    if (_isAppInForeground != isAppInForeground && mounted) {
      setState(() => _isAppInForeground = isAppInForeground);
    }
  }

  void _onVideoVisibilityChanged(String videoKey, double visibleFraction) {
    _videoVisibility[videoKey] = visibleFraction;

    final visibleVideos = _videoVisibility.entries
        .where((entry) => entry.value >= 0.65)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final nextActiveVideoKey =
        visibleVideos.isEmpty ? null : visibleVideos.first.key;

    if (_activeVideoKey != nextActiveVideoKey && mounted) {
      setState(() => _activeVideoKey = nextActiveVideoKey);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      if (!_isLoading && _hasMore) {
        _fetchMoreData();
      }
    }
  }

  Future<void> _fetchInitialData() async {
    if (id.isEmpty) return;

    setState(() {
      _isLoading = true;
      _hasMore = true;
      _nextCursor = null;
    });

    await _fetchFeedPage(reset: true);
  }

  Future<void> _fetchMoreData() async {
    if (!_hasMore || _isLoading || id.isEmpty) return;

    setState(() => _isLoading = true);
    await _fetchFeedPage(reset: false);
  }

  Future<void> _fetchFeedPage({required bool reset}) async {
    _FeedPageResult page;

    try {
      page = await _fetchNewFeedPage(reset: reset);
    } catch (e) {
      try {
        page = await _fetchLegacyFeedPage(reset: reset);
      } catch (_) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        showToast(context, 'Unable to load feed', constants.warning);
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      if (reset) {
        _feedItems
          ..clear()
          ..addAll(page.items);
      } else {
        final existingIds = _feedItems.map((item) => item.id).toSet();
        _feedItems
            .addAll(page.items.where((item) => !existingIds.contains(item.id)));
      }
      _feedItems.sort(_compareFeedItems);
      _nextCursor = page.nextCursor;
      _hasMore = page.hasMore;
      _isLoading = false;
    });
  }

  int _compareFeedItems(FeedItem a, FeedItem b) {
    final aDate = DateTime.tryParse(a.sentAt);
    final bDate = DateTime.tryParse(b.sentAt);
    if (aDate != null && bDate != null) {
      final dateCompare = bDate.compareTo(aDate);
      if (dateCompare != 0) return dateCompare;
    }
    return b.id.compareTo(a.id);
  }

  Future<_FeedPageResult> _fetchNewFeedPage({required bool reset}) async {
    final queryParams = <String, String>{
      'actorId': id,
      'limit': _feedPageSize.toString(),
      if (!reset && _nextCursor != null) 'cursor': _nextCursor!,
    };

    try {
      final result = await get(
        Uri.parse(APIUrls.getUrl(
            '${APIUrls.feed}${APIUrls.pass}/U7/$id', queryParams)),
        headers: {'Accept': 'application/json'},
      );
      final jsonObject = _decodeFeedResponse(result);

      if (jsonObject['status'] != 200) {
        throw StateError(
            jsonObject['message']?.toString() ?? 'Feed unavailable');
      }

      final showData = (jsonObject['data'] as List? ?? []);
      return _FeedPageResult(
        items: showData
            .map((json) => FeedItem.fromJson(Map<String, dynamic>.from(json)))
            .toList(),
        hasMore: jsonObject['hasMore'] == true,
        nextCursor: jsonObject['nextCursor']?.toString(),
      );
    } catch (_) {
      rethrow;
    }
  }

  Future<_FeedPageResult> _fetchLegacyFeedPage({required bool reset}) async {
    final offset = reset ? 0 : _feedItems.length;
    final result = await get(
      Uri.parse(APIUrls.getUrl('${APIUrls.feed}${APIUrls.pass}/1/$offset', {})),
      headers: {'Accept': 'application/json'},
    );
    final jsonObject = _decodeFeedResponse(result);

    if (jsonObject['status'] != 200) {
      throw StateError(jsonObject['message']?.toString() ?? 'Feed unavailable');
    }

    final showData = (jsonObject['data'] as List? ?? []);
    final reactionsData = (jsonObject['reactions'] as List? ?? []);
    final reactions = reactionsData
        .map((json) => FeedReaction.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    _feedReactions.addAll(reactions.where((incoming) {
      return !_feedReactions.any((existing) => existing.id == incoming.id);
    }));

    return _FeedPageResult(
      items: showData
          .map((json) => FeedItem.fromJson(Map<String, dynamic>.from(json)))
          .toList(),
      hasMore: showData.length >= 10,
    );
  }

  void _showPostBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PostBottomSheet(
        name: name,
        sender: sender,
        role: role,
        onPostSuccess: (newItem) {
          setState(() {
            _feedItems.insert(0, newItem);
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPublish =
        role.toLowerCase() == constants.superAdmin.toLowerCase() ||
            role.toLowerCase() == constants.globalAdmin.toLowerCase();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        title: Text(
          'Feed',
          style: GoogleFonts.montserrat(
            textStyle: Theme.of(context).textTheme.headlineSmall,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          canPublish
              ? ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF048563),
                    foregroundColor: const Color(0xFFFFFFFF),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    elevation: 2,
                  ),
                  onPressed: _showPostBottomSheet,
                  child: Text(
                    'New Post',
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              : sizedBox(0),
          const SizedBox(width: 12),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchInitialData,
        child: _feedItems.isEmpty && !_isLoading
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedInbox,
                      color: Colors.grey.shade300,
                      size: 40,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No feed items yet',
                      style: GoogleFonts.montserrat(
                        textStyle: Theme.of(context).textTheme.bodyLarge,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey,
                      ),
                    )
                  ],
                ),
              )
            : ListView.separated(
                controller: _scrollController,
                padding: const EdgeInsets.only(bottom: 180),
                itemCount: _feedItems.length + (_isLoading ? 1 : 0),
                separatorBuilder: (context, index) =>
                    Divider(height: 1, color: Colors.grey.shade100),
                itemBuilder: (context, index) {
                  if (index < _feedItems.length) {
                    return FeedCard(
                      key: ValueKey('feed-${_feedItems[index].id}'),
                      item: _feedItems[index],
                      currentUserId: id,
                      reactions: _feedReactions,
                      activeVideoKey: _activeVideoKey,
                      isAppInForeground: _isAppInForeground,
                      onVideoVisibilityChanged: _onVideoVisibilityChanged,
                    );
                  }

                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class FeedCard extends StatefulWidget {
  final FeedItem item;
  final String currentUserId;
  final List<FeedReaction> reactions;
  final String? activeVideoKey;
  final bool isAppInForeground;
  final void Function(String videoKey, double visibleFraction)
      onVideoVisibilityChanged;

  const FeedCard({
    super.key,
    required this.item,
    required this.currentUserId,
    required this.reactions,
    required this.activeVideoKey,
    required this.isAppInForeground,
    required this.onVideoVisibilityChanged,
  });

  @override
  State<FeedCard> createState() => _FeedCardState();
}

class _FeedCardState extends State<FeedCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isReacting = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.4).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _timeAgo() {
    try {
      final postDate = DateTime.parse(widget.item.sentAt);
      final difference = DateTime.now().difference(postDate);
      if (difference.inDays > 0) {
        return DateFormat('d-MMM-yy', 'en_US').format(postDate);
      }
      if (difference.inHours > 0) return '${difference.inHours} hours ago';
      if (difference.inMinutes > 0) return '${difference.inMinutes} min ago';
      return 'just now';
    } catch (e) {
      return widget.item.sentAt;
    }
  }

  bool get _hasReacted {
    return widget.item.likedByCurrentUser ||
        widget.reactions.any((reaction) =>
            reaction.feedId == widget.item.id &&
            reaction.sender == widget.currentUserId);
  }

  Future<void> _react() async {
    if (_hasReacted || _isReacting) return;

    HapticFeedback.selectionClick();
    setState(() => _isReacting = true);
    _controller.forward().then((_) => _controller.reverse());

    try {
      final result = await get(
        Uri.parse(APIUrls.getUrl(
            '${APIUrls.feed}${APIUrls.pass}/1.5/${widget.item.id}/${widget.currentUserId}/NULL/1',
            {})),
        headers: {'Accept': 'application/json'},
      );
      final jsonObject = _decodeFeedResponse(result);

      if (jsonObject['status'] == 200) {
        if (!mounted) return;
        setState(() {
          widget.item.reactions += 1;
          widget.item.likedByCurrentUser = true;
          widget.reactions.add(FeedReaction(
            id: int.tryParse(jsonObject['reactionId']?.toString() ?? '') ?? 0,
            feedId: widget.item.id,
            sender: widget.currentUserId,
            sentAt: DateTime.now().toIso8601String(),
            message: 'NULL',
            type: 1,
          ));
        });
        if (!mounted) return;
        showToast(context, 'Reaction sent!', constants.success);
      } else {
        if (!mounted) return;
        showToast(context, 'Failed to react', constants.warning);
      }
    } catch (e) {
      if (!mounted) return;
      showToast(context, 'Error reacting to post', constants.warning);
    } finally {
      if (mounted) setState(() => _isReacting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasReacted = _hasReacted;
    final iconColor = hasReacted ? const Color(0xFF048563) : Colors.grey;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.item.name,
                              style: GoogleFonts.inter(
                                textStyle:
                                    Theme.of(context).textTheme.bodyLarge,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          const SizedBox(width: 4),
                          widget.item.role.toLowerCase() != 'dealer'
                              ? const Icon(Icons.verified,
                                  size: 16, color: Color(0xFF42A5F5))
                              : const SizedBox.shrink(),
                        ],
                      ),
                    ),
                    Text(
                      _timeAgo(),
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.item.authorIsActive != 1) ...[
            const SizedBox(height: 3),
            Text(
              'Inactive author',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            widget.item.message,
            style: const TextStyle(
              fontSize: 16,
              height: 1.3,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '#${widget.item.category}',
            style: const TextStyle(
              color: Colors.green,
              fontWeight: FontWeight.w500,
            ),
          ),
          AttachmentGallery(
            feedId: widget.item.id,
            attachments: widget.item.attachments,
            activeVideoKey: widget.activeVideoKey,
            isAppInForeground: widget.isAppInForeground,
            onVideoVisibilityChanged: widget.onVideoVisibilityChanged,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: hasReacted ? null : _react,
                child: _ActionBtn(
                  icon: _isReacting
                      ? SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: iconColor,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                Colors.grey),
                          ),
                        )
                      : ScaleTransition(
                          scale: _scaleAnimation,
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedStar,
                            strokeWidth: hasReacted ? 2 : 1,
                            color: iconColor,
                            size: 22,
                          ),
                        ),
                  count: widget.item.reactions,
                  iconColor: iconColor,
                ),
              ),
              if (widget.item.modifiedOn != null &&
                  widget.item.modifiedOn!.isNotEmpty)
                Text(
                  'Edited',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class AttachmentGallery extends StatelessWidget {
  final int feedId;
  final List<FeedAttachment> attachments;
  final String? activeVideoKey;
  final bool isAppInForeground;
  final void Function(String videoKey, double visibleFraction)
      onVideoVisibilityChanged;

  const AttachmentGallery({
    super.key,
    required this.feedId,
    required this.attachments,
    required this.activeVideoKey,
    required this.isAppInForeground,
    required this.onVideoVisibilityChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();

    final images =
        attachments.where((attachment) => attachment.kind == 'image').toList();
    final videos =
        attachments.where((attachment) => attachment.kind == 'video').toList();
    final documents = attachments
        .where((attachment) => attachment.kind == 'document')
        .toList();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (images.isNotEmpty) _ImageAttachmentGrid(images: images),
          ...videos.map((attachment) {
            final videoKey =
                '$feedId-${attachment.id ?? attachment.storagePath}';
            return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: FeedVideoPreview(
                key: ValueKey('feed-video-$videoKey'),
                attachment: attachment,
                isActive: activeVideoKey == videoKey,
                isAppInForeground: isAppInForeground,
                onVisibilityChanged: (visibleFraction) =>
                    onVideoVisibilityChanged(videoKey, visibleFraction),
              ),
            );
          }),
          if (documents.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: documents
                    .map((attachment) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DocumentAttachmentTile(attachment: attachment),
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _ImageAttachmentGrid extends StatelessWidget {
  final List<FeedAttachment> images;

  const _ImageAttachmentGrid({required this.images});

  @override
  Widget build(BuildContext context) {
    final visibleImages = images.take(4).toList();
    final single = visibleImages.length == 1;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: single
          ? _ImageAttachmentTile(
              attachment: visibleImages.first,
              height: 260,
              remainingCount: 0,
            )
          : GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
              ),
              itemCount: visibleImages.length,
              itemBuilder: (context, index) {
                final remaining =
                    index == 3 && images.length > 4 ? images.length - 4 : 0;
                return _ImageAttachmentTile(
                  attachment: visibleImages[index],
                  remainingCount: remaining,
                );
              },
            ),
    );
  }
}

class _ImageAttachmentTile extends StatelessWidget {
  final FeedAttachment attachment;
  final double? height;
  final int remainingCount;

  const _ImageAttachmentTile({
    required this.attachment,
    this.height,
    required this.remainingCount,
  });

  @override
  Widget build(BuildContext context) {
    final imageTile = Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Image.network(
            attachment.url,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: Colors.grey.shade100,
              child: const Icon(Icons.image_outlined,
                  color: Colors.black26, size: 36),
            ),
          ),
        ),
        if (remainingCount > 0)
          Container(
            color: Colors.black.withValues(alpha: 0.45),
            child: Center(
              child: Text(
                '+$remainingCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
      ],
    );

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => FeedImageScreen(attachment: attachment),
        ),
      ),
      child: height == null
          ? imageTile
          : SizedBox(height: height, child: imageTile),
    );
  }
}

class FeedImageScreen extends StatelessWidget {
  final FeedAttachment attachment;

  const FeedImageScreen({super.key, required this.attachment});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Image.network(
                  attachment.url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    final totalBytes = loadingProgress.expectedTotalBytes;
                    return SizedBox.expand(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          value: totalBytes == null
                              ? null
                              : loadingProgress.cumulativeBytesLoaded /
                                  totalBytes,
                        ),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 56,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: IconButton.filled(
                tooltip: 'Close image',
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FeedVideoPreview extends StatefulWidget {
  final FeedAttachment attachment;
  final bool isActive;
  final bool isAppInForeground;
  final ValueChanged<double> onVisibilityChanged;

  const FeedVideoPreview({
    super.key,
    required this.attachment,
    required this.isActive,
    required this.isAppInForeground,
    required this.onVisibilityChanged,
  });

  @override
  State<FeedVideoPreview> createState() => _FeedVideoPreviewState();
}

class _FeedVideoPreviewState extends State<FeedVideoPreview> {
  late final VideoPlayerController _controller;
  bool _isReady = false;
  bool _hasError = false;
  bool _isMuted = true;
  bool _wasManuallyPaused = false;

  @override
  void initState() {
    super.initState();
    _controller =
        VideoPlayerController.networkUrl(Uri.parse(widget.attachment.url));
    _initializeVideo();
  }

  @override
  void didUpdateWidget(covariant FeedVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _wasManuallyPaused = false;
    }
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.isAppInForeground != widget.isAppInForeground) {
      _syncPlayback();
    }
  }

  Future<void> _initializeVideo() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      await _controller.setVolume(0);
      if (!mounted) return;
      setState(() => _isReady = true);
      await _syncPlayback();
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  Future<void> _syncPlayback() async {
    if (!_isReady) return;
    final shouldPlay =
        widget.isActive && widget.isAppInForeground && !_wasManuallyPaused;
    if (shouldPlay) {
      await _controller.play();
    } else {
      await _controller.pause();
    }
  }

  Future<void> _togglePlayback() async {
    if (!_isReady) return;
    if (_controller.value.isPlaying) {
      _wasManuallyPaused = true;
      await _controller.pause();
    } else {
      _wasManuallyPaused = false;
      await _controller.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleMute() async {
    _isMuted = !_isMuted;
    await _controller.setVolume(_isMuted ? 0 : 1);
    if (mounted) setState(() {});
  }

  Future<void> _openFullScreen() async {
    await _controller.pause();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FeedVideoScreen(attachment: widget.attachment),
      ),
    );
    if (mounted) await _syncPlayback();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key(
          'video-visibility-${widget.attachment.id ?? widget.attachment.storagePath}'),
      onVisibilityChanged: (info) =>
          widget.onVisibilityChanged(info.visibleFraction),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: const Color(0xFF101513),
          child: AspectRatio(
            aspectRatio: _isReady ? _controller.value.aspectRatio : 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF101513)),
                if (_isReady)
                  Center(
                    child: AspectRatio(
                      aspectRatio: _controller.value.aspectRatio,
                      child: VideoPlayer(_controller),
                    ),
                  ),
                if (!_isReady && !_hasError)
                  const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white70,
                      strokeWidth: 2,
                    ),
                  ),
                if (_hasError)
                  const Center(
                    child: Icon(Icons.error_outline,
                        color: Colors.white70, size: 36),
                  ),
                if (_isReady)
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _togglePlayback,
                      child: const SizedBox.expand(),
                    ),
                  ),
                if (_isReady && !_controller.value.isPlaying)
                  const Center(
                    child: CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.black54,
                      child:
                          Icon(Icons.play_arrow, color: Colors.white, size: 36),
                    ),
                  ),
                if (_isReady)
                  Positioned(
                    top: 6,
                    right: 4,
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: _isMuted ? 'Turn sound on' : 'Mute video',
                          onPressed: _toggleMute,
                          icon: Icon(
                            _isMuted ? Icons.volume_off : Icons.volume_up,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Open full screen',
                          onPressed: _openFullScreen,
                          icon:
                              const Icon(Icons.fullscreen, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 10,
                  child: IgnorePointer(
                    child: Text(
                      widget.attachment.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FeedVideoScreen extends StatefulWidget {
  final FeedAttachment attachment;

  const FeedVideoScreen({super.key, required this.attachment});

  @override
  State<FeedVideoScreen> createState() => _FeedVideoScreenState();
}

class _FeedVideoScreenState extends State<FeedVideoScreen> {
  late final VideoPlayerController _controller;
  bool _isReady = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller =
        VideoPlayerController.networkUrl(Uri.parse(widget.attachment.url));
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      await _controller.initialize();
      if (mounted) setState(() => _isReady = true);
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.attachment.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Center(
        child: _hasError
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.white70, size: 42),
                  const SizedBox(height: 12),
                  const Text('Unable to play this video',
                      style: TextStyle(color: Colors.white)),
                  TextButton(
                    onPressed: () => launchUrl(
                      Uri.parse(widget.attachment.url),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text('Open externally'),
                  ),
                ],
              )
            : !_isReady
                ? const CircularProgressIndicator(color: Colors.white)
                : GestureDetector(
                    onTap: () {
                      setState(() {
                        _controller.value.isPlaying
                            ? _controller.pause()
                            : _controller.play();
                      });
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AspectRatio(
                          aspectRatio: _controller.value.aspectRatio,
                          child: VideoPlayer(_controller),
                        ),
                        if (!_controller.value.isPlaying)
                          const CircleAvatar(
                            radius: 30,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.play_arrow,
                                color: Colors.white, size: 38),
                          ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: VideoProgressIndicator(
                            _controller,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: Color(0xFF048563),
                              bufferedColor: Colors.white38,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class DocumentAttachmentTile extends StatelessWidget {
  final FeedAttachment attachment;

  const DocumentAttachmentTile({super.key, required this.attachment});

  Future<void> _open(BuildContext context) async {
    if (attachment.contentType == 'application/pdf') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => HomePage1(attachment.fileName, attachment.url),
        ),
      );
      return;
    }

    final uri = Uri.parse(attachment.url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        showToast(context, 'Unable to open attachment', constants.warning);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        color: const Color(0xFFF8FAF9),
      ),
      child: ListTile(
        leading: Container(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFE6F3EF),
            borderRadius: BorderRadius.circular(10),
          ),
          child:
              Icon(_documentIcon(attachment), color: const Color(0xFF048563)),
        ),
        title: Text(
          attachment.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${attachment.kind == 'video' ? 'Video' : 'Document'} · ${_formatFileSize(attachment.fileSize)}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: TextButton(
          onPressed: () => _open(context),
          child: const Text('Open'),
        ),
        onTap: () => _open(context),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final Widget icon;
  final int count;
  final Color iconColor;

  const _ActionBtn({
    required this.icon,
    required this.count,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        icon,
        const SizedBox(width: 6),
        Text(count.toString(),
            style: TextStyle(color: iconColor, fontSize: 14)),
      ],
    );
  }
}

class DraftFeedAttachment {
  final File file;
  final String fileName;
  final String contentType;
  final int fileSize;
  final String kind;
  final String extension;
  double progress;

  DraftFeedAttachment({
    required this.file,
    required this.fileName,
    required this.contentType,
    required this.fileSize,
    required this.kind,
    required this.extension,
    this.progress = 0,
  });

  FeedAttachment toUploadedAttachment(String storagePath) {
    return FeedAttachment(
      id: null,
      storagePath: storagePath,
      fileName: fileName,
      contentType: contentType,
      fileSize: fileSize,
      kind: kind,
      sortOrder: 0,
      legacy: false,
    );
  }
}

class PostBottomSheet extends StatefulWidget {
  final String sender;
  final String name;
  final String role;
  final Function(FeedItem)? onPostSuccess;

  const PostBottomSheet({
    super.key,
    required this.sender,
    required this.name,
    required this.role,
    this.onPostSuccess,
  });

  @override
  State<PostBottomSheet> createState() => _PostBottomSheetState();
}

class _PostBottomSheetState extends State<PostBottomSheet> {
  String _selectedCat = 'update';
  final List<String> _cats = ['update', 'circular', 'general'];
  final TextEditingController _messageController = TextEditingController();
  final List<DraftFeedAttachment> _attachments = [];
  bool _isPosting = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _showAttachmentPicker() {
    showModalBottomSheet(
      backgroundColor: Colors.white,
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Photos'),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickImages();
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Camera'),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickCameraImage();
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                title: const Text('Video'),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickVideo();
                },
              ),
              ListTile(
                leading: const Icon(Icons.attach_file_outlined),
                title: const Text('Documents'),
                subtitle: const Text('PDF, Word, Excel, PowerPoint'),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickDocuments();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    for (final image in images) {
      await _addImageFile(File(image.path), _basename(image.path));
    }
  }

  Future<void> _pickCameraImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image != null) {
      await _addImageFile(File(image.path), _basename(image.path));
    }
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final video = await picker.pickVideo(source: ImageSource.gallery);
    if (video != null) {
      await _addFile(File(video.path), _basename(video.path),
          forceExtension: 'mp4');
    }
  }

  Future<void> _pickDocuments() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'ppt',
        'pptx'
      ],
    );

    if (result == null) return;

    for (final file in result.files) {
      if (file.path != null) {
        await _addFile(File(file.path!), file.name);
      }
    }
  }

  Future<void> _addImageFile(File file, String originalName) async {
    File imageFile = file;
    String extension = _extensionFromName(originalName);
    String fileName = originalName;

    if (imageFile.lengthSync() > 50000 ||
        !_attachmentTypes.containsKey(extension)) {
      final result = await FlutterImageCompress.compressAndGetFile(
        imageFile.absolute.path,
        '${imageFile.absolute.path}_compressed.webp',
        minWidth: 1280,
        format: CompressFormat.webp,
        quality: 70,
      );
      if (result != null) {
        imageFile = File(result.path);
        extension = 'webp';
        fileName = '${_withoutExtension(originalName)}.webp';
      }
    }

    await _addFile(imageFile, fileName, forceExtension: extension);
  }

  Future<void> _addFile(
    File file,
    String fileName, {
    String? forceExtension,
  }) async {
    if (_attachments.length >= _maxAttachments) {
      showToast(context, 'A Feed post can have up to five attachments.',
          constants.warning);
      return;
    }

    final extension =
        (forceExtension ?? _extensionFromName(fileName)).toLowerCase();
    final spec = _attachmentTypes[extension];
    if (spec == null) {
      showToast(context, '$fileName is not a supported Feed attachment.',
          constants.warning);
      return;
    }

    final fileSize = await file.length();
    if (!mounted) return;
    if (fileSize < 1 || fileSize > _maxAttachmentBytes) {
      showToast(
          context, '$fileName must be smaller than 25 MB.', constants.warning);
      return;
    }

    setState(() {
      _attachments.add(DraftFeedAttachment(
        file: file,
        fileName: fileName,
        contentType: spec.contentType,
        fileSize: fileSize,
        kind: spec.kind,
        extension: extension,
      ));
    });
  }

  Future<List<FeedAttachment>> _uploadAttachments() async {
    if (_attachments.isEmpty) return const [];

    final storageRef =
        FirebaseStorage.instanceFor(bucket: _feedStorageBucket).ref();
    final draftId = _draftFolderId();
    final uploaded = <FeedAttachment>[];

    for (final attachment in _attachments) {
      final storagePath =
          'feed/$draftId/${_randomStorageName(attachment.extension)}';
      final uploadTask = storageRef.child(storagePath).putFile(
            attachment.file,
            SettableMetadata(contentType: attachment.contentType),
          );

      final subscription = uploadTask.snapshotEvents.listen((snapshot) {
        if (!mounted || snapshot.totalBytes == 0) return;
        setState(() {
          attachment.progress = snapshot.bytesTransferred / snapshot.totalBytes;
        });
      });

      try {
        await uploadTask;
        uploaded.add(attachment.toUploadedAttachment(storagePath));
      } finally {
        await subscription.cancel();
      }
    }

    return uploaded;
  }

  Future<void> _deleteUploadedAttachments(
      List<FeedAttachment> attachments) async {
    if (attachments.isEmpty) return;
    final storageRef =
        FirebaseStorage.instanceFor(bucket: _feedStorageBucket).ref();
    await Future.wait(attachments.map((attachment) async {
      try {
        await storageRef.child(attachment.storagePath).delete();
      } catch (_) {}
    }));
  }

  Future<void> _handlePost(
      {required String sender, required String role}) async {
    if (_messageController.text.trim().isEmpty) {
      showToast(context, 'Please enter a message', constants.warning);
      return;
    }

    setState(() => _isPosting = true);
    var uploadedAttachments = <FeedAttachment>[];

    try {
      uploadedAttachments = await _uploadAttachments();
      final payload = {
        'actorId': sender,
        'message': _messageController.text.trim(),
        'attachments': uploadedAttachments
            .map((attachment) => attachment.toCreatePayload())
            .toList(),
      };

      final result = await post(
        Uri.parse(APIUrls.getUrl('${APIUrls.feed}${APIUrls.pass}/U9', {})),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(payload),
      );
      final jsonObject = _decodeFeedResponse(result);

      if (jsonObject['status'] == 200 && jsonObject['data'] != null) {
        final newItem =
            FeedItem.fromJson(Map<String, dynamic>.from(jsonObject['data']));
        widget.onPostSuccess?.call(newItem);
        if (!mounted) return;
        showToast(context, 'Posted successfully', constants.success);
        Navigator.pop(context);
      } else {
        await _deleteUploadedAttachments(uploadedAttachments);
        if (!mounted) return;
        showToast(
          context,
          jsonObject['message']?.toString() ?? 'Failed to post',
          constants.warning,
        );
      }
    } catch (e) {
      await _deleteUploadedAttachments(uploadedAttachments);
      if (!mounted) return;
      showToast(context, 'An error occurred', constants.warning);
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  Widget _attachmentPreview(DraftFeedAttachment attachment, int index) {
    final isImage = attachment.kind == 'image';
    final isVideo = attachment.kind == 'video';
    final progress = attachment.progress;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        color: Colors.grey.shade50,
      ),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: isImage
                    ? Image.file(
                        attachment.file,
                        height: 48,
                        width: 48,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        height: 48,
                        width: 48,
                        color: const Color(0xFFE6F3EF),
                        child: Icon(
                          isVideo
                              ? Icons.movie_outlined
                              : Icons.insert_drive_file_outlined,
                          color: const Color(0xFF048563),
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attachment.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${attachment.kind} · ${_formatFileSize(attachment.fileSize)}',
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _isPosting
                    ? null
                    : () => setState(() => _attachments.removeAt(index)),
                icon: const Icon(Icons.close, size: 18),
              )
            ],
          ),
          if (_isPosting && progress > 0 && progress < 1) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              color: const Color(0xFF048563),
              backgroundColor: Colors.grey.shade200,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'New post',
                style: GoogleFonts.inter(
                  textStyle: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _isPosting ? null : () => Navigator.pop(context),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.grey)),
                  ),
                  ElevatedButton(
                    onPressed: _isPosting
                        ? null
                        : () => _handlePost(
                              sender: widget.sender,
                              role: widget.role,
                            ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF048563),
                      shape: const StadiumBorder(),
                    ),
                    child: _isPosting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Post',
                            style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
              TextField(
                controller: _messageController,
                maxLines: 4,
                maxLength: 2000,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: "What's on your mind?",
                  border: InputBorder.none,
                ),
              ),
              if (_attachments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: _attachments
                        .asMap()
                        .entries
                        .map((entry) =>
                            _attachmentPreview(entry.value, entry.key))
                        .toList(),
                  ),
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _cats
                      .map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            backgroundColor: Colors.white,
                            label: Text('#$c'),
                            selected: _selectedCat == c,
                            onSelected: _isPosting
                                ? null
                                : (s) => setState(() => _selectedCat = c),
                            selectedColor: const Color(0x33048563),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  IconButton(
                    onPressed:
                        _isPosting || _attachments.length >= _maxAttachments
                            ? null
                            : _showAttachmentPicker,
                    icon: const HugeIcon(
                      icon: HugeIcons.strokeRoundedAttachment01,
                      color: Colors.black,
                    ),
                  ),
                  Text(
                    '${_attachments.length}/$_maxAttachments attachments · 25 MB each',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
