import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:telsoworld/core/constants/api_endpoints.dart';
import 'package:telsoworld/core/constants/app_colors.dart';
import 'package:telsoworld/core/services/session_token_store.dart';

/// ---------------------------------------------------------------------------
/// 🛡️ UgcModerationSheet
/// Shared User-Generated Content safety controls:
///   • Three-dot options sheet (Share, Copy Link, Report Content, Block Creator)
///   • Categorized Report reason modal + backend POST /api/reporter/report
///   • User blocking + Blocked Users manager
///   • Community Guidelines, 13+ Age Policy & Safety Center sheet
/// ---------------------------------------------------------------------------
class UgcModerationSheet {
  static const List<Map<String, String>> _reportReasons = [
    {
      'title': 'Sensitive or Graphic Content',
      'subtitle': 'Death scenes, violence, accidents, or disturbing imagery',
    },
    {
      'title': 'Adult or Mature Content (18+)',
      'subtitle': 'Nudity, sexually suggestive, or age-restricted material',
    },
    {
      'title': 'Child Safety Concern (CSAE)',
      'subtitle': 'Any content exploiting, harming, or endangering minors',
    },
    {
      'title': 'Harassment or Hate Speech',
      'subtitle': 'Bullying, abuse, religious incitement, or hateful attacks',
    },
    {
      'title': 'Spam or Misleading Content',
      'subtitle': 'Fake giveaways, scams, repetitive spam, or impersonation',
    },
  ];

  /// Opens the unified options bottom sheet for a post, reel, story, or ad.
  static void showPostOptions(
    BuildContext context, {
    required int contentId,
    required String contentType, // 'video' | 'photo' | 'story' | 'ad'
    required int creatorUserId,
    required String creatorName,
    required String shareUrl,
    required String subject,
    bool isSelf = false,
    VoidCallback? onHideContent,
    void Function(int blockedUserId)? onBlockUser,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF161622) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF121212);
    final subColor = isDark ? Colors.white60 : const Color(0xFF6B7280);

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              if (shareUrl.isNotEmpty) ...[
                ListTile(
                  leading: Icon(Icons.share_rounded, color: textColor),
                  title: Text('Share', style: TextStyle(color: textColor, fontWeight: FontWeight.w500)),
                  onTap: () {
                    Get.back();
                    Share.share(
                      'Watch this on Telso World! $shareUrl',
                      subject: subject,
                    );
                  },
                ),
                ListTile(
                  leading: Icon(Icons.link_rounded, color: textColor),
                  title: Text('Copy link', style: TextStyle(color: textColor, fontWeight: FontWeight.w500)),
                  onTap: () {
                    Get.back();
                    Clipboard.setData(ClipboardData(text: shareUrl));
                    Get.snackbar(
                      'Link Copied',
                      'Link copied to clipboard.',
                      backgroundColor: const Color(0xFF1E1E24),
                      colorText: Colors.white,
                      snackPosition: SnackPosition.BOTTOM,
                    );
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Color(0xFFFF5252)),
                title: const Text(
                  'Report Content',
                  style: TextStyle(color: Color(0xFFFF5252), fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Flag inappropriate, sensitive, or policy-violating content',
                  style: TextStyle(color: subColor, fontSize: 11.5),
                ),
                onTap: () {
                  Get.back();
                  showReportReasonsSheet(
                    context,
                    contentId: contentId,
                    contentType: contentType,
                    creatorUserId: creatorUserId,
                    onReported: onHideContent,
                  );
                },
              ),
              if (!isSelf && creatorUserId > 0)
                ListTile(
                  leading: const Icon(Icons.block_rounded, color: Color(0xFFFF9800)),
                  title: Text(
                    'Block @${creatorName.replaceAll('@', '')}',
                    style: const TextStyle(color: Color(0xFFFF9800), fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Hide all posts, reels, stories, and messages from this user',
                    style: TextStyle(color: subColor, fontSize: 11.5),
                  ),
                  onTap: () {
                    Get.back();
                    confirmAndBlockUser(
                      context,
                      targetUserId: creatorUserId,
                      creatorName: creatorName,
                      onBlocked: () => onBlockUser?.call(creatorUserId),
                    );
                  },
                ),
              ListTile(
                leading: Icon(Icons.shield_outlined, color: subColor),
                title: Text(
                  'Safety & Community Guidelines',
                  style: TextStyle(color: textColor, fontSize: 13.5),
                ),
                onTap: () {
                  Get.back();
                  showSafetyPoliciesSheet(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the reason selector sheet for reporting UGC.
  static void showReportReasonsSheet(
    BuildContext context, {
    required int contentId,
    required String contentType,
    required int creatorUserId,
    VoidCallback? onReported,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF161622) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF121212);
    final subColor = isDark ? Colors.white60 : const Color(0xFF6B7280);

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Text(
                  'Why are you reporting this?',
                  style: TextStyle(color: textColor, fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your report is anonymous. Reported content will be hidden from your feed and reviewed within 24 hours.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
                const SizedBox(height: 12),
                ..._reportReasons.map(
                  (item) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    leading: const Icon(Icons.report_problem_outlined, color: Color(0xFFFF5252), size: 22),
                    title: Text(
                      item['title']!,
                      style: TextStyle(color: textColor, fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      item['subtitle']!,
                      style: TextStyle(color: subColor, fontSize: 11.5),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: subColor),
                    onTap: () {
                      Get.back();
                      _submitReport(
                        contentId: contentId,
                        contentType: contentType,
                        creatorUserId: creatorUserId,
                        reason: item['title']!,
                        onReported: onReported,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  static Future<void> _submitReport({
    required int contentId,
    required String contentType,
    required int creatorUserId,
    required String reason,
    VoidCallback? onReported,
  }) async {
    try {
      final token = await SessionTokenStore.getToken();
      final body = <String, dynamic>{
        'reason': reason,
        'content_type': contentType,
        if (creatorUserId > 0) 'reported_user_id': creatorUserId,
        if (contentType == 'story') 'story_id': contentId else 'video_id': contentId,
      };

      final res = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}${ApiEndpoints.reportContent}'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      onReported?.call();
      if (res.statusCode == 200 || res.statusCode == 201) {
        Get.snackbar(
          'Report Submitted',
          'Thank you. This content has been hidden and sent to our moderation team.',
          backgroundColor: const Color(0xFF1E1E24),
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
        );
      }
    } catch (_) {
      onReported?.call();
      Get.snackbar(
        'Hidden',
        'This content has been hidden from your feed.',
        backgroundColor: const Color(0xFF1E1E24),
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  /// Confirmation dialog + API call to block a creator globally across Feed/Reels/Chat.
  static Future<void> confirmAndBlockUser(
    BuildContext context, {
    required int targetUserId,
    required String creatorName,
    VoidCallback? onBlocked,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanHandle = creatorName.replaceAll('@', '');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C28) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Block @$cleanHandle?',
          style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'You will no longer see reels, posts, stories, or direct messages from @$cleanHandle. You can unblock anytime from your Profile drawer.',
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: isDark ? Colors.white60 : Colors.black54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5252)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Block', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final token = await SessionTokenStore.getToken();
      await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}${ApiEndpoints.blockUser}/$targetUserId'),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 15));

      onBlocked?.call();
      Get.snackbar(
        'User Blocked',
        '@$cleanHandle has been blocked and removed from your feed.',
        backgroundColor: const Color(0xFF1E1E24),
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (_) {
      onBlocked?.call();
    }
  }

  /// Displays Community Guidelines, Terms of Service, Privacy Policy & 13+ Safety Policy.
  static void showSafetyPoliciesSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF14141D) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF121212);
    final subColor = isDark ? Colors.white70 : const Color(0xFF4B5563);
    final cardBg = isDark ? const Color(0xFF1E1E2A) : const Color(0xFFF3F4F6);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.82,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: AppColors.primaryPink, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Safety, Terms & Community Guidelines',
                    style: TextStyle(color: textColor, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: Icon(Icons.close_rounded, color: subColor),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                children: [
                  _policyCard(
                    cardBg,
                    textColor,
                    subColor,
                    '1. Eligibility & Teen Safety (13+)',
                    'Telso World is intended strictly for individuals aged 13 years and older. Underage accounts or harmful content targeting minors are strictly prohibited.',
                  ),
                  _policyCard(
                    cardBg,
                    textColor,
                    subColor,
                    '2. Community Guidelines & Content Rating',
                    'Users must not upload graphic violence, death/tragedy imagery, nudity, hate speech, religious incitement, or illegal content. All user-generated uploads are subject to moderation.',
                  ),
                  _policyCard(
                    cardBg,
                    textColor,
                    subColor,
                    '3. Instant Report & Block Controls',
                    'Tap the three-dot menu (⋮) on any feed post, reel, or story to report objectionable content or block any creator. Reported items are immediately hidden and reviewed within 24 hours.',
                  ),
                  _policyCard(
                    cardBg,
                    textColor,
                    subColor,
                    '4. Privacy, Account Deletion & Policies Online',
                    'Full web policies are always accessible at:\n'
                    '• Terms: https://telsoworld.com/terms\n'
                    '• Privacy: https://telsoworld.com/privacy-policy\n'
                    '• Child Safety: https://telsoworld.com/child-safety\n'
                    '• Delete Account: https://telsoworld.com/delete-account\n'
                    '• Trust & Safety Email: safety@telsoworld.com',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _policyCard(Color bg, Color titleColor, Color bodyColor, String title, String body) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: bodyColor, fontSize: 12.5, height: 1.45)),
        ],
      ),
    );
  }

  /// Displays & allows unblocking blocked users from Profile Drawer.
  static void showBlockedUsersSheet(BuildContext context, {VoidCallback? onChanged}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BlockedUsersSheet(onChanged: onChanged),
    );
  }
}

class _BlockedUsersSheet extends StatefulWidget {
  final VoidCallback? onChanged;
  const _BlockedUsersSheet({this.onChanged});

  @override
  State<_BlockedUsersSheet> createState() => _BlockedUsersSheetState();
}

class _BlockedUsersSheetState extends State<_BlockedUsersSheet> {
  bool _loading = true;
  List<Map<String, dynamic>> _blocked = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final token = await SessionTokenStore.getToken();
      final res = await http.get(
        Uri.parse('${ApiEndpoints.baseUrl}${ApiEndpoints.blockedList}'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        final list = (j['data'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
        if (mounted) setState(() => _blocked = list);
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _unblock(int userId) async {
    try {
      final token = await SessionTokenStore.getToken();
      await http.post(
        Uri.parse('${ApiEndpoints.baseUrl}${ApiEndpoints.blockUser}/$userId'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      setState(() => _blocked.removeWhere((u) => u['id'].toString() == userId.toString()));
      widget.onChanged?.call();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF14141D) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF121212);
    final subColor = isDark ? Colors.white60 : const Color(0xFF6B7280);

    return Container(
      height: MediaQuery.of(context).size.height * 0.55,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black12,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('Blocked Accounts', style: TextStyle(color: textColor, fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPink))
                : _blocked.isEmpty
                    ? Center(child: Text('No blocked accounts.', style: TextStyle(color: subColor)))
                    : ListView.builder(
                        itemCount: _blocked.length,
                        itemBuilder: (_, i) {
                          final u = _blocked[i];
                          final id = int.tryParse(u['id']?.toString() ?? '') ?? 0;
                          final username = u['username']?.toString() ?? 'user';
                          final name = u['name']?.toString() ?? username;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppColors.primaryPink.withValues(alpha: 0.15),
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: const TextStyle(color: AppColors.primaryPink, fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(name, style: TextStyle(color: textColor, fontWeight: FontWeight.w600)),
                            subtitle: Text('@$username', style: TextStyle(color: subColor, fontSize: 12)),
                            trailing: TextButton(
                              onPressed: () => _unblock(id),
                              child: const Text('Unblock', style: TextStyle(color: AppColors.primaryPink, fontWeight: FontWeight.bold)),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
