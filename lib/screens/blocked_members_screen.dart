import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/tokens.dart';

/// Members this person has blocked in Circle, with a way to unblock.
/// Labels are what they saw when they blocked, so anonymous authors stay
/// anonymous here.
class BlockedMembersScreen extends StatefulWidget {
  final AppTokens t;
  final String token;
  const BlockedMembersScreen({super.key, required this.t, required this.token});

  @override
  State<BlockedMembersScreen> createState() => _BlockedMembersScreenState();
}

class _BlockedMembersScreenState extends State<BlockedMembersScreen> {
  List<Map<String, dynamic>> _blocks = [];
  bool _loading = true;
  String? _error;

  AppTokens get t => widget.t;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final blocks = await ApiService.getBlockedMembers(token: widget.token);
      if (!mounted) return;
      setState(() {
        _blocks = blocks;
        _loading = false;
      });
    } on UnauthorizedException {
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not load blocked members.';
        _loading = false;
      });
    }
  }

  String _blockedWhen(dynamic raw) {
    final created = DateTime.tryParse(raw?.toString() ?? '');
    if (created == null) return 'Blocked';
    final local = created.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inMinutes < 1) return 'Blocked just now';
    if (diff.inHours < 1) return 'Blocked ${diff.inMinutes}m ago';
    if (diff.inDays < 1) return 'Blocked ${diff.inHours}h ago';
    if (diff.inDays < 7) return 'Blocked ${diff.inDays}d ago';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return 'Blocked ${local.day} ${months[local.month - 1]}';
  }

  Future<void> _unblock(Map<String, dynamic> block) async {
    final id = block['id'];
    if (id is! int) return;
    try {
      await ApiService.unblockMember(token: widget.token, blockId: id);
      if (!mounted) return;
      setState(() => _blocks.remove(block));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unblocked.')),
      );
    } on UnauthorizedException {
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'Could not unblock this member.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        elevation: 0,
        iconTheme: IconThemeData(color: t.text),
        title: Text('Blocked members', style: AppTypography.playfair(18, t.text)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: t.accent))
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: AppTypography.lato400(14, t.muted),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: Text(
                        'Try again',
                        style: AppTypography.lato700(14, t.accent),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : _blocks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'You haven\'t blocked anyone.\nUse the ⋯ menu on a Circle post or comment to block a member.',
                  textAlign: TextAlign.center,
                  style: AppTypography.lato400(14, t.muted, height: 1.6),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(18),
              itemCount: _blocks.length,
              separatorBuilder: (_, _) => Divider(color: t.border, height: 1),
              itemBuilder: (_, i) {
                final block = _blocks[i];
                final snippet = block['snippet']?.toString().trim() ?? '';
                final when = _blockedWhen(block['created_at']);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  isThreeLine: snippet.isNotEmpty,
                  title: Text(
                    block['label']?.toString() ?? 'a mama',
                    style: AppTypography.lato700(14, t.text),
                  ),
                  subtitle: Text(
                    snippet.isEmpty ? when : '“$snippet”\n$when',
                    style: AppTypography.lato400(13, t.muted, height: 1.4),
                  ),
                  trailing: TextButton(
                    onPressed: () => _unblock(block),
                    child: Text(
                      'Unblock',
                      style: AppTypography.lato700(13, t.accent),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
