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
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    block['label']?.toString() ?? 'a mama',
                    style: AppTypography.lato700(14, t.text),
                  ),
                  subtitle: Text(
                    'Blocked',
                    style: AppTypography.lato400(12, t.muted),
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
