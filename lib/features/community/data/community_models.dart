import 'package:flutter/material.dart' show IconData, Icons;

class Community {
  const Community({
    required this.id,
    required this.kind,
    required this.name,
    required this.memberCount,
  });

  final String id;
  final String kind; // general | department | level | course
  final String name;
  final int memberCount;

  bool get allowsAnonymous => kind == 'general' || kind == 'department';

  IconData get icon {
    switch (kind) {
      case 'general':
        return Icons.public_rounded;
      case 'department':
        return Icons.apartment_rounded;
      case 'level':
        return Icons.school_rounded;
      default:
        return Icons.menu_book_rounded;
    }
  }

  String get kindLabel {
    switch (kind) {
      case 'general':
        return 'Campus-wide';
      case 'department':
        return 'Your department';
      case 'level':
        return 'Your level';
      default:
        return 'Course community';
    }
  }

  factory Community.fromMap(Map<String, dynamic> m) => Community(
        id: m['community_id'] as String,
        kind: m['community_kind'] as String,
        name: m['community_name'] as String,
        memberCount: (m['member_count'] as num).toInt(),
      );
}

class Post {
  const Post({
    required this.id,
    required this.communityId,
    required this.kind,
    required this.body,
    required this.isPinned,
    required this.isAnonymous,
    required this.createdAt,
    required this.likeCount,
    required this.commentCount,
    required this.likedByMe,
    required this.isMine,
    this.authorName,
    this.imagePath,
    this.authorAvatar,
  });

  final String id;
  final String communityId;
  final String kind; // discussion | question | announcement
  final String body;
  final bool isPinned;
  final bool isAnonymous;
  final DateTime createdAt;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final bool isMine;
  final String? authorName;
  final String? imagePath;
  final String? authorAvatar;

  bool get isPoll => kind == 'poll';

  String get displayAuthor => isAnonymous ? 'Anonymous' : (authorName ?? 'Student');

  factory Post.fromMap(Map<String, dynamic> m) => Post(
        id: m['id'] as String,
        communityId: m['community_id'] as String,
        kind: m['kind'] as String,
        body: m['body'] as String,
        isPinned: (m['is_pinned'] as bool?) ?? false,
        isAnonymous: (m['is_anonymous'] as bool?) ?? false,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        likeCount: (m['like_count'] as num).toInt(),
        commentCount: (m['comment_count'] as num).toInt(),
        likedByMe: (m['liked_by_me'] as bool?) ?? false,
        isMine: (m['is_mine'] as bool?) ?? false,
        authorName: m['author_name'] as String?,
        imagePath: m['image_path'] as String?,
        authorAvatar: m['author_avatar'] as String?,
      );
}

class PollOption {
  const PollOption({
    required this.id,
    required this.label,
    required this.votes,
    required this.myVote,
    required this.total,
  });

  final String id;
  final String label;
  final int votes;
  final bool myVote;
  final int total;

  factory PollOption.fromMap(Map<String, dynamic> m) => PollOption(
        id: m['option_id'] as String,
        label: m['label'] as String,
        votes: (m['votes'] as num).toInt(),
        myVote: (m['my_vote'] as bool?) ?? false,
        total: (m['total'] as num).toInt(),
      );
}

class PostComment {
  const PostComment({
    required this.id,
    required this.body,
    required this.authorName,
    required this.createdAt,
    required this.isMine,
  });

  final String id;
  final String body;
  final String authorName;
  final DateTime createdAt;
  final bool isMine;

  factory PostComment.fromMap(Map<String, dynamic> m) => PostComment(
        id: m['id'] as String,
        body: m['body'] as String,
        authorName: (m['author_name'] as String?) ?? 'Student',
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        isMine: (m['is_mine'] as bool?) ?? false,
      );
}

class ReportItem {
  const ReportItem({
    required this.id,
    required this.targetType,
    required this.reason,
    required this.createdAt,
    this.details,
    this.snippet,
    this.authorName,
  });

  final String id;
  final String targetType; // post | comment | material
  final String reason;
  final DateTime createdAt;
  final String? details;
  final String? snippet;
  final String? authorName;

  factory ReportItem.fromMap(Map<String, dynamic> m) => ReportItem(
        id: m['report_id'] as String,
        targetType: m['target_type'] as String,
        reason: m['reason'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        details: m['details'] as String?,
        snippet: m['snippet'] as String?,
        authorName: m['author_name'] as String?,
      );
}

class FeedQuery {
  const FeedQuery(this.communityId, [this.search = '']);

  final String communityId;
  final String search;

  @override
  bool operator ==(Object other) =>
      other is FeedQuery &&
      other.communityId == communityId &&
      other.search == search;

  @override
  int get hashCode => Object.hash(communityId, search);
}

const reportReasons = {
  'spam': 'Spam or advertising',
  'harassment': 'Harassment or bullying',
  'inappropriate': 'Inappropriate content',
  'misinformation': 'False information or a scam',
  'other': 'Something else',
};
