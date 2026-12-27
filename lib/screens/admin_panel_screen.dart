import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../theme/aura_theme.dart';

class AdminPanelScreen extends StatefulWidget {
  final SupabaseService supabase;

  const AdminPanelScreen({super.key, required this.supabase});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  List<AdminUserRecord> _users = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  final _announceCtrl = TextEditingController();
  bool _savingAnnounce = false;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _announceCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final usersF = widget.supabase.adminFetchUsers();
    final annF = widget.supabase.fetchAnnouncement();
    final (users, err) = await usersF;
    final ann = await annF;
    if (!mounted) return;
    _announceCtrl.text = ann;
    setState(() {
      _users = users;
      _error = err;
      _loading = false;
    });
  }

  String _fmtDate(String iso) {
    if (iso.isEmpty) return 'Never';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} $hh:$mm';
  }

  Future<void> _saveAnnouncement(String msg) async {
    setState(() => _savingAnnounce = true);
    final err = await widget.supabase.adminSetAnnouncement(msg);
    if (!mounted) return;
    setState(() => _savingAnnounce = false);
    if (err == null) {
      if (msg.isEmpty) _announceCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.isEmpty ? 'Announcement cleared!' : 'Broadcast sent to all users!')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $err')));
    }
  }

  Future<void> _showCreateUserDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool saving = false;
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final textCol = AuraColors.text(ctx);
          final cardCol = AuraColors.card(ctx);
          return AlertDialog(
            backgroundColor: cardCol,
            title: Text('Create New Account', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: textCol),
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(color: textCol),
                    decoration: const InputDecoration(labelText: 'Email Address'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    style: TextStyle(color: textCol),
                    decoration: const InputDecoration(labelText: 'Password (min 6 chars)'),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(err!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final email = emailCtrl.text.trim();
                        final pass = passCtrl.text;
                        if (!email.contains('@')) {
                          setDlg(() => err = 'Enter a valid email');
                          return;
                        }
                        if (pass.length < 6) {
                          setDlg(() => err = 'Password must be at least 6 characters');
                          return;
                        }
                        setDlg(() {
                          saving = true;
                          err = null;
                        });
                        final res = await widget.supabase.adminCreateUser(
                          email: email,
                          password: pass,
                          username: nameCtrl.text.trim(),
                        );
                        if (!ctx.mounted) return;
                        if (res == null) {
                          Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Account created: $email')),
                            );
                          }
                          _loadUsers();
                        } else {
                          setDlg(() {
                            saving = false;
                            err = res;
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Create'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleBan(AdminUserRecord user) async {
    final nextBan = !user.isBanned;
    final err = await widget.supabase.adminSetUserBan(user.id, nextBan);
    if (!mounted) return;
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(nextBan ? 'Blocked ${user.email}' : 'Unblocked ${user.email}')),
      );
      _loadUsers();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $err')));
    }
  }

  Future<void> _showResetPasswordDialog(AdminUserRecord user) async {
    final passCtrl = TextEditingController();
    bool obscure = true;
    bool saving = false;
    String? err;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final textCol = AuraColors.text(ctx);
          final subCol = AuraColors.subtext(ctx);
          final cardCol = AuraColors.card(ctx);
          final accentCol = AuraColors.accent(ctx);
          return AlertDialog(
            backgroundColor: cardCol,
            title: Text('Reset Password', style: TextStyle(color: textCol, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.email, style: TextStyle(color: accentCol, fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: obscure,
                  style: TextStyle(color: textCol),
                  decoration: InputDecoration(
                    labelText: 'New Password (min 6 chars)',
                    labelStyle: TextStyle(color: subCol, fontSize: 13),
                    suffixIcon: IconButton(
                      icon: Icon(obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: subCol),
                      onPressed: () => setDlg(() => obscure = !obscure),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final p = passCtrl.text;
                        if (p.length < 6) {
                          setDlg(() => err = 'Password must be at least 6 characters');
                          return;
                        }
                        setDlg(() {
                          saving = true;
                          err = null;
                        });
                        final res = await widget.supabase.adminResetPassword(user.id, p);
                        if (!ctx.mounted) return;
                        if (res == null) {
                          Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Password updated for ${user.email}')),
                            );
                          }
                        } else {
                          setDlg(() {
                            saving = false;
                            err = res;
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Update Password'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteUser(AdminUserRecord user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuraColors.card(ctx),
        title: Text('Delete Account?', style: TextStyle(color: AuraColors.text(ctx), fontWeight: FontWeight.bold)),
        content: Text(
          'Permanently delete ${user.email} and all their playlists?',
          style: TextStyle(color: AuraColors.subtext(ctx)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF4D4D)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final err = await widget.supabase.adminDeleteUser(user.id);
    if (!mounted) return;
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted ${user.email}')));
      _loadUsers();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final cardCol = AuraColors.card(context);
    final accentCol = AuraColors.accent(context);
    final borderCol = AuraColors.border(context);

    final filtered = _users.where((u) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return u.email.toLowerCase().contains(q) || u.username.toLowerCase().contains(q);
    }).toList();

    final totalPlaylists = _users.fold<int>(0, (sum, u) => sum + u.playlistCount);

    return Scaffold(
      backgroundColor: AuraColors.bg(context),
      appBar: AppBar(
        title: Text('Admin Panel', style: TextStyle(color: accentCol, fontWeight: FontWeight.w900)),
        iconTheme: IconThemeData(color: textCol),
        actions: [
          TextButton.icon(
            onPressed: _showCreateUserDialog,
            icon: Icon(Icons.person_add_rounded, color: accentCol, size: 19),
            label: Text('New User', style: TextStyle(color: accentCol, fontWeight: FontWeight.bold)),
          ),
          IconButton(
            tooltip: 'Refresh Accounts',
            onPressed: _loadUsers,
            icon: Icon(Icons.refresh_rounded, color: accentCol),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live Announcement Broadcast Card
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardCol,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accentCol.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.campaign_rounded, color: accentCol, size: 19),
                    const SizedBox(width: 6),
                    Text('Global Announcement Banner', style: TextStyle(color: textCol, fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _announceCtrl,
                        style: TextStyle(color: textCol, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Message for all users (Home screen)...',
                          hintStyle: TextStyle(color: subCol, fontSize: 12),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _savingAnnounce ? null : () => _saveAnnouncement(_announceCtrl.text.trim()),
                      child: const Text('Send'),
                    ),
                    IconButton(
                      tooltip: 'Clear Banner',
                      onPressed: _savingAnnounce ? null : () => _saveAnnouncement(''),
                      icon: Icon(Icons.clear_rounded, color: subCol, size: 19),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardCol,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: Column(
                      children: [
                        Text('${_users.length}', style: TextStyle(color: accentCol, fontSize: 19, fontWeight: FontWeight.w900)),
                        Text('Total Accounts', style: TextStyle(color: subCol, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardCol,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: Column(
                      children: [
                        Text('$totalPlaylists', style: TextStyle(color: accentCol, fontSize: 19, fontWeight: FontWeight.w900)),
                        Text('Total Playlists', style: TextStyle(color: subCol, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              style: TextStyle(color: textCol),
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: 'Search user by email or name...',
                hintStyle: TextStyle(color: subCol, fontSize: 13),
                prefixIcon: Icon(Icons.search_rounded, color: accentCol),
                filled: true,
                fillColor: cardCol,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderCol),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AuraColors.accentOrange))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.admin_panel_settings_rounded, color: Color(0xFFFF6B6B), size: 42),
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 13),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Run updated AURA_Admin_Setup.sql in Supabase SQL Editor.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: subCol, fontSize: 12),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _loadUsers,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        color: AuraColors.accentOrange,
                        onRefresh: _loadUsers,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final u = filtered[i];
                            final isSelf = u.email.toLowerCase() == SupabaseService.adminEmail;
                            return Card(
                              color: cardCol,
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: u.isBanned
                                      ? const Color(0xFFFF6B6B).withValues(alpha: 0.7)
                                      : (isSelf ? accentCol.withValues(alpha: 0.6) : borderCol),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor: u.isBanned ? const Color(0xFFFF6B6B) : AuraColors.accentOrange,
                                          child: Text(
                                            u.username.isNotEmpty ? u.username[0].toUpperCase() : 'U',
                                            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      u.username,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(color: textCol, fontWeight: FontWeight.bold, fontSize: 15),
                                                    ),
                                                  ),
                                                  if (isSelf) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: accentCol.withValues(alpha: 0.16),
                                                        borderRadius: BorderRadius.circular(6),
                                                      ),
                                                      child: Text('ADMIN', style: TextStyle(color: accentCol, fontSize: 9, fontWeight: FontWeight.w900)),
                                                    ),
                                                  ],
                                                  if (u.isBanned) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFFF4D4D).withValues(alpha: 0.2),
                                                        borderRadius: BorderRadius.circular(6),
                                                      ),
                                                      child: const Text('BLOCKED', style: TextStyle(color: Color(0xFFFF6B6B), fontSize: 9, fontWeight: FontWeight.w900)),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              Text(u.email, style: TextStyle(color: subCol, fontSize: 12.5)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Last Login: ${_fmtDate(u.lastSignInAt)}  •  Joined: ${_fmtDate(u.createdAt)}',
                                      style: TextStyle(color: subCol, fontSize: 11.5),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${u.playlistCount} Playlists  •  ${u.favoriteCount} Favorites',
                                      style: TextStyle(color: accentCol, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            onPressed: () => _showResetPasswordDialog(u),
                                            icon: Icon(Icons.lock_reset_rounded, size: 17, color: accentCol),
                                            label: Text('Reset Pass', style: TextStyle(color: accentCol, fontSize: 12)),
                                          ),
                                        ),
                                        if (!isSelf) ...[
                                          const SizedBox(width: 8),
                                          OutlinedButton.icon(
                                            onPressed: () => _toggleBan(u),
                                            icon: Icon(
                                              u.isBanned ? Icons.lock_open_rounded : Icons.block_rounded,
                                              size: 16,
                                              color: u.isBanned ? accentCol : const Color(0xFFFFB020),
                                            ),
                                            label: Text(
                                              u.isBanned ? 'Unblock' : 'Block',
                                              style: TextStyle(
                                                color: u.isBanned ? accentCol : const Color(0xFFFFB020),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            tooltip: 'Delete Account',
                                            onPressed: () => _confirmDeleteUser(u),
                                            icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF6B6B)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
