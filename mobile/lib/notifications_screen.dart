import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _client = Supabase.instance.client;
  bool _loading = true;
  bool _working = false;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Iniciá sesión para consultar tus notificaciones.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final rows = await _client
          .from('app_notifications')
          .select(
            'id,title,body,notification_type,related_id,is_read,created_at',
          )
          .eq('recipient_id', user.id)
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No se pudieron cargar las notificaciones: $error';
      });
    }
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['is_read'] == true) return;
    final user = _client.auth.currentUser;
    if (user == null) return;
    final id = item['id'];
    try {
      await _client
          .from('app_notifications')
          .update({'is_read': true})
          .eq('id', id)
          .eq('recipient_id', user.id);
      if (!mounted) return;
      setState(() {
        item['is_read'] = true;
      });
    } catch (error) {
      if (mounted) _message('No se pudo marcar como leída: $error');
    }
  }

  Future<void> _markAllRead() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    setState(() => _working = true);
    try {
      await _client
          .from('app_notifications')
          .update({'is_read': true})
          .eq('recipient_id', user.id)
          .eq('is_read', false);
      if (!mounted) return;
      setState(() {
        for (final item in _items) {
          item['is_read'] = true;
        }
        _working = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _working = false);
        _message('No se pudieron marcar todas como leídas: $error');
      }
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  IconData _iconFor(String? type) {
    switch (type) {
      case 'appointment_request':
        return Icons.calendar_month_outlined;
      case 'adoption':
        return Icons.volunteer_activism_outlined;
      case 'community':
        return Icons.forum_outlined;
      case 'business':
        return Icons.storefront_outlined;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} · $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((item) => item['is_read'] != true).length;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F7F2),
        foregroundColor: const Color(0xFF174B3A),
        title: const Text(
          'Notificaciones',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: _working ? null : _markAllRead,
              child: const Text('Marcar todas'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : _items.isEmpty
                  ? RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 150),
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 58,
                            color: Color(0xFF78847D),
                          ),
                          SizedBox(height: 14),
                          Center(
                            child: Text(
                              'Todavía no tenés notificaciones.',
                              style: TextStyle(
                                color: Color(0xFF24342D),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(height: 6),
                          Center(
                            child: Text(
                              'Acá vas a ver novedades y solicitudes relacionadas con tu cuenta.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF78847D)),
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final isRead = item['is_read'] == true;
                          return Card(
                            color: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isRead
                                    ? const Color(0xFFE5F0E9)
                                    : const Color(0xFF23845B),
                                width: isRead ? 1 : 1.3,
                              ),
                            ),
                            child: ListTile(
                              onTap: () => _markRead(item),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE5F0E9),
                                child: Icon(
                                  _iconFor(item['notification_type']?.toString()),
                                  color: const Color(0xFF174B3A),
                                ),
                              ),
                              title: Text(
                                item['title']?.toString() ?? 'Notificación',
                                style: TextStyle(
                                  fontWeight: isRead
                                      ? FontWeight.w600
                                      : FontWeight.w800,
                                  color: const Color(0xFF174B3A),
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if ((item['body'] ?? '')
                                        .toString()
                                        .isNotEmpty)
                                      Text(item['body'].toString()),
                                    const SizedBox(height: 6),
                                    Text(
                                      _dateLabel(item['created_at']),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF78847D),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              trailing: isRead
                                  ? const Icon(
                                      Icons.check,
                                      color: Color(0xFF78847D),
                                      size: 18,
                                    )
                                  : const Icon(
                                      Icons.circle,
                                      color: Color(0xFF23845B),
                                      size: 10,
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
