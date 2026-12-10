import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

const _green = Color(0xFF174B3A);
const _mint = Color(0xFFE5F0E9);
const _cream = Color(0xFFF8F7F2);
const _ink = Color(0xFF24342D);
const _muted = Color(0xFF78847D);

class PetMatchScreen extends StatefulWidget {
  const PetMatchScreen({super.key});
  @override
  State<PetMatchScreen> createState() => _PetMatchScreenState();
}

class _PetMatchScreenState extends State<PetMatchScreen> {
  final _db = Supabase.instance.client;
  List<Map<String, dynamic>> _pets = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final user = _db.auth.currentUser;
      if (user == null) throw Exception('Iniciá sesión para descubrir mascotas.');
      final rows = await _db.from('pets').select().neq('owner_id', user.id).order('created_at', ascending: false);
      if (!mounted) return;
      setState(() { _pets = List<Map<String, dynamic>>.from(rows); _loading = false; _error = null; });
    } catch (e) { if (!mounted) return; setState(() { _loading = false; _error = 'No se pudieron cargar las mascotas. Comprobá que existan perfiles públicos y la conexión.'; }); }
  }
  Future<void> _like(Map<String, dynamic> pet) async {
    final user = _db.auth.currentUser;
    if (user == null) return;
    try {
      await _db.from('pet_match_likes').insert({'sender_id': user.id, 'pet_id': pet['id']});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('¡Me gusta enviado!')));
      setState(() => _pets.removeWhere((p) => p['id'] == pet['id']));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ya enviaste un me gusta o falta aplicar la migración 004.')));
    }
  }
  @override
  Widget build(BuildContext context) => _page('PET MATCH', 'Conocé mascotas y encontrá nuevas conexiones.', Icons.favorite_rounded,
    _loading ? const Center(child: CircularProgressIndicator()) : _error != null ? _retry(_error!, _load) : _pets.isEmpty ? const _Empty(text: 'Todavía no hay otras mascotas publicadas. ¡Volvé pronto!') : ListView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: _pets.length, itemBuilder: (context, i) {
      final p = _pets[i]; final photo = p['photo_url']?.toString();
      return Card(color: Colors.white, clipBehavior: Clip.antiAlias, margin: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (photo != null && photo.isNotEmpty) Image.network(photo, height: 210, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(height: 100, child: Icon(Icons.pets, size: 50))) else const SizedBox(height: 110, child: Icon(Icons.pets, size: 55, color: _muted)),
        Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p['name']?.toString() ?? 'Mascota', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _green)), Text('${p['species'] ?? 'Mascota'} · ${p['breed'] ?? 'Raza no especificada'} · ${p['sex'] ?? 'Sexo no informado'}', style: const TextStyle(color: _muted)), if ((p['description'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p['description'].toString())), const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => _like(p), icon: const Icon(Icons.favorite), label: const Text('Me gusta')))]))
      ]));
    }));
}

class PetShopScreen extends StatelessWidget {
  const PetShopScreen({super.key});
  static const _items = [
    ('Alimentación', 'Alimentos balanceados, snacks y opciones especiales', Icons.ramen_dining_rounded),
    ('Paseo y transporte', 'Correas, pretales, collares y transportadoras', Icons.directions_walk_rounded),
    ('Higiene y cuidado', 'Shampoo, cepillos, arena sanitaria y limpieza', Icons.cleaning_services_rounded),
    ('Descanso y juego', 'Camas, mantas, juguetes y enriquecimiento', Icons.toys_rounded),
  ];
  @override
  Widget build(BuildContext context) => _page('PET SHOP', 'Productos para acompañar cada etapa de su vida.', Icons.shopping_bag_rounded, Column(children: [
    Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: _mint, borderRadius: BorderRadius.circular(18)), child: const Text('Explorá categorías y encontrá comercios de Corrientes. Las compras y los pagos se coordinan directamente con cada vendedor; PET CONECTA no procesa pagos en esta etapa.', style: TextStyle(color: _green, height: 1.5))),
    const SizedBox(height: 14), ..._items.map((item) => Card(color: Colors.white, child: ListTile(leading: CircleAvatar(backgroundColor: _mint, child: Icon(item.$3, color: _green)), title: Text(item.$1, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(item.$2), trailing: const Icon(Icons.chevron_right), onTap: () async { final uri = Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${item.$1} para mascotas Corrientes Argentina'}); await launchUrl(uri, mode: LaunchMode.externalApplication); }))),
    const SizedBox(height: 10), OutlinedButton.icon(onPressed: () => launchUrl(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': 'pet shop Corrientes Argentina'}), mode: LaunchMode.externalApplication), icon: const Icon(Icons.storefront), label: const Text('Buscar pet shops en Corrientes')),
  ]));
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}
class _CommunityScreenState extends State<CommunityScreen> {
  final _db = Supabase.instance.client; final _text = TextEditingController();
  List<Map<String, dynamic>> _posts = []; bool _loading = true; bool _saving = false;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _text.dispose(); super.dispose(); }
  Future<void> _load() async { try { final rows = await _db.from('community_posts').select().eq('is_visible', true).order('created_at', ascending: false); if (!mounted) return; setState(() { _posts = List<Map<String, dynamic>>.from(rows); _loading = false; }); } catch (_) { if (mounted) setState(() => _loading = false); } }
  Future<void> _publish() async { final user = _db.auth.currentUser; if (user == null) { _message('Iniciá sesión para publicar.'); return; } if (_text.text.trim().length < 5) { _message('Escribí un mensaje un poco más completo.'); return; } setState(() => _saving = true); try { await _db.from('community_posts').insert({'author_id': user.id, 'body': _text.text.trim()}); _text.clear(); await _load(); } catch (_) { _message('No se pudo publicar. Verificá que esté aplicada la migración 004.'); } finally { if (mounted) setState(() => _saving = false); } }
  void _message(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  @override
  Widget build(BuildContext context) => _page(
    'COMUNIDAD',
    'Un espacio para compartir, aprender y ayudarnos.',
    Icons.groups_rounded,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Compartí con la comunidad', style: TextStyle(fontWeight: FontWeight.bold, color: _green)),
                const SizedBox(height: 10),
                TextField(
                  controller: _text,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(hintText: 'Contanos una historia, consulta o consejo...', border: OutlineInputBorder()),
                ),
                FilledButton(onPressed: _saving ? null : _publish, child: Text(_saving ? 'Publicando...' : 'Publicar')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_posts.isEmpty)
          const _Empty(text: 'Todavía no hay publicaciones. ¡Podés iniciar la conversación!')
        else
          ..._posts.map((p) => Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p['body']?.toString() ?? '', style: const TextStyle(fontSize: 15, height: 1.45)),
                  const SizedBox(height: 8),
                  Text(_date(p['created_at']), style: const TextStyle(color: _muted, fontSize: 12)),
                ],
              ),
            ),
          )),
      ],
    ),
  );
}

class AdminScreen extends StatefulWidget { const AdminScreen({super.key}); @override State<AdminScreen> createState() => _AdminScreenState(); }
class _AdminScreenState extends State<AdminScreen> {
  final _db = Supabase.instance.client; bool _loading = true; bool _allowed = false; Map<String, int> _counts = {};
  @override void initState() { super.initState(); _check(); }
  Future<void> _check() async { try { final id = _db.auth.currentUser?.id; if (id == null) throw Exception(); final row = await _db.from('platform_admins').select('user_id').eq('user_id', id).maybeSingle(); if (row == null) { if (mounted) setState(() { _loading = false; _allowed = false; }); return; } final tables = ['profiles', 'pets', 'adoptions', 'lost_found_reports', 'community_posts']; final values = <String, int>{}; for (final t in tables) { try { final result = await _db.from(t).select('id'); values[t] = result.length; } catch (_) { values[t] = -1; } } if (mounted) setState(() { _counts = values; _allowed = true; _loading = false; }); } catch (_) { if (mounted) setState(() { _loading = false; _allowed = false; }); } }
  @override Widget build(BuildContext context) => _page('ADMINISTRACIÓN', 'Panel privado de gestión de PET CONECTA.', Icons.admin_panel_settings_rounded, _loading ? const Center(child: CircularProgressIndicator()) : !_allowed ? const _Empty(text: 'Esta cuenta no tiene permisos de administración. El acceso se habilita agregando su UUID a platform_admins en Supabase.') : Column(children: [..._counts.entries.map((e) => Card(color: Colors.white, child: ListTile(leading: const Icon(Icons.analytics_outlined, color: _green), title: Text(e.key), trailing: Text(e.value < 0 ? 'Sin acceso' : '${e.value}', style: const TextStyle(fontWeight: FontWeight.bold))))), const Text('Revisá reportes y contenido antes de tomar medidas. Las políticas de seguridad de Supabase controlan el acceso a los datos.', style: TextStyle(color: _muted, height: 1.5))]));
}

Widget _page(String title, String subtitle, IconData icon, Widget child) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(gradient: const LinearGradient(colors: [_green, Color(0xFF23845B)]), borderRadius: BorderRadius.circular(22)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: const Color(0xFFC6A66B), size: 34), const SizedBox(height: 12), Text(title, style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800)), const SizedBox(height: 6), Text(subtitle, style: const TextStyle(color: Colors.white, height: 1.4))])), const SizedBox(height: 18), child])));
Widget _retry(String text, Future<void> Function() retry) => Column(children: [Text(text, textAlign: TextAlign.center), const SizedBox(height: 10), OutlinedButton(onPressed: retry, child: const Text('Reintentar'))]);
class _Empty extends StatelessWidget { final String text; const _Empty({required this.text}); @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: _mint, borderRadius: BorderRadius.circular(16)), child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: _green, height: 1.5))); }
String _date(dynamic value) { final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal(); if (d == null) return ''; return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}'; }
