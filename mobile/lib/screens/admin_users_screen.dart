import 'package:flutter/material.dart';
import '../app_navigator.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';

// Admin xem danh sách tài khoản và cấp / bỏ quyền admin
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<dynamic> _users = [];
  bool _loading = true;
  bool _loi = false;
  String? _myId;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _loading = true;
      _loi = false;
    });
    final me = await AuthStorage.getUser();
    final users = await ApiService.getUsers();
    if (!mounted) return;
    setState(() {
      _myId = me?['id']?.toString();
      _users = users ?? [];
      _loi = users == null;
      _loading = false;
    });
  }

  Future<void> _doiQuyen(Map<String, dynamic> user) async {
    final laAdmin = user['role'] == 'admin';
    final laChinhMinh = user['_id'].toString() == _myId;
    final roleMoi = laAdmin ? 'user' : 'admin';

    // Hỏi lại trước khi đổi quyền
    final dongY = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(laAdmin ? 'Bỏ quyền admin?' : 'Cấp quyền admin?'),
        content: Text(
          laChinhMinh
              ? 'Đây là tài khoản của bạn. Sau khi bỏ quyền, bạn sẽ không vào được màn quản trị nữa.'
              : laAdmin
                  ? '${user['full_name']} (${user['username']}) sẽ trở thành tài khoản thường.'
                  : '${user['full_name']} (${user['username']}) sẽ có toàn quyền duyệt sự cố và quản lý tài khoản.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đồng ý')),
        ],
      ),
    );
    if (dongY != true || !mounted) return;

    final result = await ApiService.setUserRole(user['_id'].toString(), roleMoi);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result['message'])),
    );

    if (result['success'] == true) {
      if (laChinhMinh && roleMoi == 'user') {
        // Tự bỏ quyền của mình: chuyển về màn của tài khoản thường
        final me = await AuthStorage.getUser();
        if (me != null) {
          me['role'] = 'user';
          await AuthStorage.saveUser(me);
          AppNavigator.openHome(me);
        }
        return;
      }
      _loadUsers();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý tài khoản'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadUsers),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loi
              ? const Center(child: Text('Không tải được danh sách tài khoản'))
              : RefreshIndicator(
                  onRefresh: _loadUsers,
                  child: ListView.separated(
                    itemCount: _users.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final u = Map<String, dynamic>.from(_users[index]);
                      final laAdmin = u['role'] == 'admin';
                      final laChinhMinh = u['_id'].toString() == _myId;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: laAdmin ? Colors.orange : Colors.blueGrey,
                          foregroundColor: Colors.white,
                          child: Icon(laAdmin ? Icons.admin_panel_settings : Icons.person),
                        ),
                        title: Text(
                          laChinhMinh ? '${u['full_name']} (bạn)' : '${u['full_name']}',
                        ),
                        subtitle: Text('${u['username']} · ${laAdmin ? 'Admin' : 'Người dùng'}'),
                        trailing: TextButton(
                          onPressed: () => _doiQuyen(u),
                          child: Text(
                            laAdmin ? 'Bỏ admin' : 'Cấp admin',
                            style: TextStyle(color: laAdmin ? Colors.red : Colors.blue),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
