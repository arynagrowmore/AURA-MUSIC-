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

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final (users, err) = await widget.supabase.adminFetchUsers();
    if (!mounted) return;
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
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Password updated for ${user.email}')),
                          );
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
          IconButton(
            tooltip: 'Refresh Accounts',
            onPressed: _loadUsers,
            icon: Icon(Icons.refresh_rounded, color: accentCol),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardCol,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: Column(
                      children: [
                        Text('${_users.length}', style: TextStyle(color: accentCol, fontSize: 20, fontWeight: FontWeight.w900)),
                        Text('Total Accounts', style: TextStyle(color: subCol, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardCol,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: Column(
                      children: [
                        Text('$totalPlaylists', style: TextStyle(color: accentCol, fontSize: 20, fontWeight: FontWeight.w900)),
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
                                'Run supabase_admin_setup.sql in Supabase SQL Editor first.',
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
                                side: BorderSide(color: isSelf ? accentCol.withValues(alpha: 0.6) : borderCol),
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
                                          backgroundColor: AuraColors.accentOrange,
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
                                            label: Text('Reset Password', style: TextStyle(color: accentCol, fontSize: 12)),
                                          ),
                                        ),
                                        if (!isSelf) ...[
                                          const SizedBox(width: 8),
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
