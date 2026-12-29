import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class PublicAnnouncements extends StatefulWidget {
  const PublicAnnouncements({super.key});
  @override
  State<PublicAnnouncements> createState() => _PublicAnnouncementsState();
}

class _PublicAnnouncementsState extends State<PublicAnnouncements> {
  final db = Supabase.instance.client;
  final sessionId = _makeUuid();
  List<Map<String, dynamic>> items = [];
  int index = 0;
  Timer? timer;
  bool loading = true;

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }

  Future<void> load() async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final rows = await db.from('app_announcements')
        .select('id,title,body,image_url,link_url,advertiser_name,advertiser_type,city,province,whatsapp,media_type,display_seconds')
        .eq('active', true).eq('status', 'active')
        .lte('starts_at', now).gt('expires_at', now).order('created_at');
      if (!mounted) return;
      timer?.cancel();
      setState(() { items = List<Map<String, dynamic>>.from(rows); index = 0; loading = false; });
      if (items.isNotEmpty) record('impression', items.first);
      schedule();
    } catch (_) { if (mounted) setState(() => loading = false); }
  }

  void schedule() {
    timer?.cancel();
    if (items.isEmpty) {
      timer = Timer(const Duration(seconds: 60), load);
      return;
    }
    if (items.length == 1) {
      timer = Timer(const Duration(seconds: 60), load);
      return;
    }
    final seconds = (items[index]['display_seconds'] as num?)?.toInt() ?? 10;
    timer = Timer(Duration(seconds: seconds), () {
      if (!mounted) return;
      if (items.length < 2) { load(); return; }
      setState(() => index = (index + 1) % items.length);
      record('impression', items[index]);
      schedule();
    });
  }

  Future<void> record(String event, Map<String, dynamic> item) async {
    try {
      await db.rpc('track_announcement_event', params: {
        'p_announcement_id': item['id'], 'p_event_type': event, 'p_session_id': sessionId,
      });
    } catch (_) {}
  }

  Future<void> open(String event, String? raw, Map<String, dynamic> item) async {
    if (raw == null || raw.trim().isEmpty) return;
    await record(event, item);
    final uri = Uri.tryParse(raw.trim());
    if (uri != null && uri.hasScheme) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (loading || items.isEmpty) return const SizedBox.shrink();
    final a = items[index];
    final media = a['image_url']?.toString();
    final video = a['media_type'] == 'video';
    return Card(margin: const EdgeInsets.only(bottom: 22), clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (media != null && media.isNotEmpty && !video)
          Image.network(media, height: 175, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(height: 75, child: Icon(Icons.campaign, size: 40)))
        else if (video)
          InkWell(onTap: () => open('click', media, a),
            child: Container(height: 120, color: const Color(0xFFE5F0E9),
              child: const Center(child: Icon(Icons.play_circle_fill, size: 58, color: Color(0xFF174B3A))))),
        Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.campaign_outlined, color: Color(0xFF23845B)),
            const SizedBox(width: 7),
            const Text('ANUNCIO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)),
            const Spacer(),
            Text((index + 1).toString() + '/' + items.length.toString(), style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
          const SizedBox(height: 7),
          Text(a['title']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF174B3A))),
          if ((a['body'] ?? '').toString().isNotEmpty) ...[const SizedBox(height: 5), Text(a['body'].toString())],
          if ((a['city'] ?? '').toString().isNotEmpty) Text(a['city'].toString() + ', ' + (a['province'] ?? '').toString(), style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            if ((a['whatsapp'] ?? '').toString().isNotEmpty)
              OutlinedButton.icon(onPressed: () {
                final number = a['whatsapp'].toString().replaceAll(RegExp(r'[^0-9]'), '');
                open('whatsapp_click', 'https://wa.me/' + number, a);
              }, icon: const Icon(Icons.chat), label: const Text('WhatsApp')),
            if ((a['link_url'] ?? '').toString().isNotEmpty)
              FilledButton.icon(onPressed: () => open('website_click', a['link_url'].toString(), a),
                icon: const Icon(Icons.open_in_new), label: const Text('Conocer más')),
          ]),
        ])),
      ]),
    );
  }
}

String _makeUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return h.substring(0, 8) + '-' + h.substring(8, 12) + '-' + h.substring(12, 16) + '-' + h.substring(16, 20) + '-' + h.substring(20);
}
