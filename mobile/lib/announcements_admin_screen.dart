import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
class AnnouncementsAdminScreen extends StatefulWidget {
  const AnnouncementsAdminScreen({super.key});
  @override
  State<AnnouncementsAdminScreen> createState() => _AnnouncementsAdminScreenState();
}

class _AnnouncementsAdminScreenState extends State<AnnouncementsAdminScreen> {
  final db = Supabase.instance.client;
  final picker = ImagePicker();
  bool loading = true, busy = false;
  String? error;
  final TextEditingController _rateController = TextEditingController();
  int? _rate;
  List<Map<String, dynamic>> ads = [];
  final Map<String, Map<String, int>> metrics = {};

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _rateController.dispose(); super.dispose(); }

  void message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final allowed = await db.rpc('is_admin') as bool? ?? false;
      if (!allowed) throw Exception('Esta cuenta no tiene permisos de administración.');
      final pricing = await db.from('announcement_pricing').select('price_per_10_seconds_ars').eq('id', 1).maybeSingle();
      final rows = await db.from('app_announcements').select('*').order('created_at', ascending: false).limit(200);
      final events = await db.from('announcement_events').select('announcement_id,event_type');
      metrics.clear();
      for (final event in events) {
        final id = event['announcement_id'].toString();
        final type = event['event_type'].toString();
        final counts = metrics.putIfAbsent(id, () => {'impression': 0, 'click': 0, 'whatsapp_click': 0, 'website_click': 0});
        counts[type] = (counts[type] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() { ads = List<Map<String, dynamic>>.from(rows); _rate = (pricing?['price_per_10_seconds_ars'] as num?)?.toInt(); _rateController.text = _rate?.toString() ?? ''; loading = false; });
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); loading = false; });
    }
  }


  Future<void> _saveRate() async {
    final value = int.tryParse(_rateController.text.trim());
    if (value == null || value <= 0) { message('Ingresá un importe en pesos mayor que cero.'); return; }
    setState(() => busy = true);
    try {
      await db.from('announcement_pricing').upsert({'id': 1, 'price_per_10_seconds_ars': value, 'updated_by': db.auth.currentUser?.id});
      if (mounted) setState(() => _rate = value);
      message('Tarifa guardada. Ya podés activar campañas.');
    } catch (e) { message('No se pudo guardar la tarifa: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<String?> _uploadImage() async {
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1800);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) throw Exception('La imagen supera el límite de 10 MB.');
    final ext = file.name.toLowerCase().split('.').last;
    final mime = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
    final path = 'campaigns/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await db.storage.from('app-announcements').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    return db.storage.from('app-announcements').getPublicUrl(path);
  }

  Future<String?> _uploadVideo() async {
    final file = await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 60));
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 50 * 1024 * 1024) throw Exception('El video supera el límite de 50 MB.');
    final path = 'campaigns/${DateTime.now().microsecondsSinceEpoch}.mp4';
    await db.storage.from('app-announcements').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'video/mp4'));
    return db.storage.from('app-announcements').getPublicUrl(path);
  }

  DateTime _expires(DateTime start, int amount, String unit) {
    if (unit == 'hours') return start.add(Duration(hours: amount));
    final days = unit == 'weeks' ? 7 : unit == 'months' ? 30 : 1;
    return start.add(Duration(days: amount * days));
  }

  Future<void> _edit([Map<String, dynamic>? ad]) async {
    final title = TextEditingController(text: ad?['title']?.toString() ?? '');
    final body = TextEditingController(text: ad?['body']?.toString() ?? '');
    final advertiser = TextEditingController(text: ad?['advertiser_name']?.toString() ?? '');
    final city = TextEditingController(text: ad?['city']?.toString() ?? '');
    final province = TextEditingController(text: ad?['province']?.toString() ?? '');
    final whatsapp = TextEditingController(text: ad?['whatsapp']?.toString() ?? '');
    final link = TextEditingController(text: ad?['link_url']?.toString() ?? '');
    final duration = TextEditingController(text: (ad?['duration_value'] ?? 7).toString());
    String type = ad?['advertiser_type']?.toString() ?? 'local';
    String unit = ad?['duration_unit']?.toString() ?? 'days';
    String status = ad?['status']?.toString() ?? 'draft';
    String? image = ad?['image_url']?.toString();
    String mediaType = ad?['media_type']?.toString() ?? 'image';
    int displaySeconds = (ad?['display_seconds'] as num?)?.toInt() ?? 10;
    bool uploading = false;
    final key = GlobalKey<FormState>();

    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: Text(ad == null ? 'Nuevo anuncio' : 'Editar anuncio'),
        content: SizedBox(width: 500, child: SingleChildScrollView(child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: advertiser, decoration: const InputDecoration(labelText: 'Anunciante / empresa'), validator: (v) => v == null || v.trim().isEmpty ? 'Campo obligatorio' : null),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'Alcance'), items: const [DropdownMenuItem(value: 'local', child: Text('Local')), DropdownMenuItem(value: 'national', child: Text('Nacional'))], onChanged: (v) => refresh(() => type = v ?? 'local')),
          const SizedBox(height: 8),
          TextFormField(controller: title, maxLength: 80, decoration: const InputDecoration(labelText: 'Título'), validator: (v) => v == null || v.trim().length < 3 || v.trim().length > 80 ? 'Ingresá entre 3 y 80 caracteres.' : null),
          const SizedBox(height: 8),
          TextFormField(controller: body, maxLines: 3, maxLength: 300, decoration: const InputDecoration(labelText: 'Descripción')),
          if (type == 'local') ...[
            const SizedBox(height: 8),
            TextFormField(controller: city, decoration: const InputDecoration(labelText: 'Localidad')),
            const SizedBox(height: 8),
            TextFormField(controller: province, decoration: const InputDecoration(labelText: 'Provincia')),
          ],
          const SizedBox(height: 8),
          TextFormField(controller: whatsapp, decoration: const InputDecoration(labelText: 'WhatsApp de contacto'), keyboardType: TextInputType.phone),
          const SizedBox(height: 8),
          TextFormField(controller: link, decoration: const InputDecoration(labelText: 'Enlace web (https://)'), keyboardType: TextInputType.url, validator: (v) => (v == null || v.trim().isEmpty || v.trim().startsWith('https://')) ? null : 'El enlace debe comenzar con https://'),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: uploading ? null : () async {
                refresh(() => uploading = true);
                try { final url = await _uploadImage(); if (url != null) refresh(() { image = url; mediaType = 'image'; }); }
                catch (e) { message('No se pudo subir la imagen: $e'); }
                finally { refresh(() => uploading = false); }
              },
              icon: const Icon(Icons.image_outlined),
              label: const Text('Subir imagen / flyer'),
            ),
            OutlinedButton.icon(
              onPressed: uploading ? null : () async {
                refresh(() => uploading = true);
                try { final url = await _uploadVideo(); if (url != null) refresh(() { image = url; mediaType = 'video'; }); }
                catch (e) { message('No se pudo subir el video: $e'); }
                finally { refresh(() => uploading = false); }
              },
              icon: const Icon(Icons.video_library_outlined),
              label: const Text('Subir video'),
            ),
          ]),
          if (uploading) const LinearProgressIndicator(),
          if (image != null && image!.isNotEmpty) TextButton.icon(onPressed: () => refresh(() { image = null; mediaType = 'image'; }), icon: const Icon(Icons.delete_outline), label: const Text('Quitar archivo')),
          Row(children: [
            Expanded(child: TextFormField(controller: duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración'), validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n < 1 || n > 365 ? '1 a 365' : null; })),
            const SizedBox(width: 8),
            Expanded(child: DropdownButtonFormField<String>(initialValue: unit, decoration: const InputDecoration(labelText: 'Unidad'), items: const [DropdownMenuItem(value: 'hours', child: Text('Horas')), DropdownMenuItem(value: 'days', child: Text('Días')), DropdownMenuItem(value: 'weeks', child: Text('Semanas')), DropdownMenuItem(value: 'months', child: Text('Meses'))], onChanged: (v) => refresh(() => unit = v ?? 'days'))),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(initialValue: displaySeconds, decoration: const InputDecoration(labelText: 'Segundos por aparición'), items: [for (int seconds = 10; seconds <= 120; seconds += 10) DropdownMenuItem(value: seconds, child: Text('${seconds} segundos'))], onChanged: (v) => refresh(() => displaySeconds = v ?? 10)),
          const SizedBox(height: 8),
          Text(_rate == null ? 'Costo por aparición: configurá la tarifa para calcularlo.' : 'Costo estimado por aparición:  items: const [DropdownMenuItem(value: 'draft', child: Text('Borrador')), DropdownMenuItem(value: 'active', child: Text('Activo')), DropdownMenuItem(value: 'paused', child: Text('Pausado')), DropdownMenuItem(value: 'blocked', child: Text('Bloqueado'))], onChanged: (v) => refresh(() => status = v ?? 'draft')),
        ])))),
        actions: [
          TextButton(onPressed: uploading ? null : () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: uploading ? null : () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(ctx, {'title': title.text.trim(), 'body': body.text.trim(), 'advertiser_name': advertiser.text.trim(), 'advertiser_type': type, 'city': city.text.trim(), 'province': province.text.trim(), 'whatsapp': whatsapp.text.trim(), 'link_url': link.text.trim(), 'image_url': image, 'media_type': mediaType, 'duration_value': int.parse(duration.text), 'duration_unit': unit, 'display_seconds': displaySeconds, 'status': status});
          }, child: const Text('Guardar')),
        ],
      )),
    );

    for (final c in [title, body, advertiser, city, province, whatsapp, link, duration]) { c.dispose(); }
    if (data == null) return;
    setState(() => busy = true);
    try {
      final now = DateTime.now().toUtc();
      data['starts_at'] = now.toIso8601String();
      data['expires_at'] = _expires(now, data['duration_value'] as int, data['duration_unit'] as String).toIso8601String();
      data['active'] = data['status'] == 'active';
      if (ad == null) { await db.from('app_announcements').insert(data); }
      else { await db.from('app_announcements').update(data).eq('id', ad['id']); }
      message('Anuncio guardado.');
      await _load();
    } catch (e) { message('No se pudo guardar: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _status(Map<String, dynamic> ad, String status) async {
    if (status == 'active' && (_rate == null || _rate! <= 0)) { message('Configurá primero la tarifa por cada 10 segundos.'); return; }
    setState(() => busy = true);
    try {
      final patch = <String, dynamic>{'status': status, 'active': status == 'active'};
      if (status == 'active') {
        final now = DateTime.now().toUtc();
        final amount = (ad['duration_value'] as num?)?.toInt() ?? 7;
        final unit = ad['duration_unit']?.toString() ?? 'days';
        patch['starts_at'] = now.toIso8601String();
        patch['expires_at'] = _expires(now, amount, unit).toIso8601String();
      }
      await db.from('app_announcements').update(patch).eq('id', ad['id']);
      await _load();
    } catch (e) { message('No se pudo cambiar el estado: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _delete(Map<String, dynamic> ad) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Eliminar anuncio'),
      content: const Text('Esta acción no se puede deshacer.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'))],
    ));
    if (ok != true) return;
    setState(() => busy = true);
    try { await db.from('app_announcements').delete().eq('id', ad['id']); await _load(); message('Anuncio eliminado.'); }
    catch (e) { message('No se pudo eliminar: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  String _state(Map<String, dynamic> ad) {
    final expiry = DateTime.tryParse(ad['expires_at']?.toString() ?? '');
    if (expiry != null && expiry.isBefore(DateTime.now())) return 'expired';
    return ad['status']?.toString() ?? ((ad['active'] == true) ? 'active' : 'paused');
  }
  String _stateLabel(String s) => switch (s) {'active' => 'Activo', 'paused' => 'Pausado', 'blocked' => 'Bloqueado', 'draft' => 'Borrador', 'expired' => 'Vencido', _ => s};
  String _date(dynamic v) { final d = DateTime.tryParse(v?.toString() ?? '')?.toLocal(); return d == null ? '—' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}'; }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF8F7F2),
    appBar: AppBar(title: const Text('Administración de anuncios'), backgroundColor: const Color(0xFFF8F7F2), foregroundColor: const Color(0xFF174B3A), actions: [IconButton(onPressed: busy ? null : _load, icon: const Icon(Icons.refresh))]),
    floatingActionButton: FloatingActionButton.extended(onPressed: busy ? null : () => _edit(), backgroundColor: const Color(0xFF174B3A), foregroundColor: Colors.white, icon: const Icon(Icons.add), label: const Text('Nuevo anuncio')),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _load, child: const Text('Reintentar'))])))
      : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Tarifa comercial', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF174B3A))),
          const SizedBox(height: 5),
          const Text('Precio en pesos por cada bloque de 10 segundos. El importe lo definís vos.'),
          const SizedBox(height: 10),
          TextField(controller: _rateController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ARS por cada 10 segundos', prefixText: '\$ ', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : _saveRate, child: const Text('Guardar tarifa'))),
          Text(_rate == null ? 'Sin tarifa: no se pueden activar anuncios.' : 'Tarifa configurada: \$' + _rate.toString() + ' ARS / 10 segundos', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]))),
        const SizedBox(height: 12),
        const Text('Campañas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF174B3A))),
        if (ads.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Todavía no hay anuncios cargados.')),
        ...ads.map((ad) {
          final id = ad['id'].toString();
          final state = _state(ad);
          final m = metrics[id] ?? const {};
          final seconds = (ad['display_seconds'] as num?)?.toInt() ?? 10;
          return Card(color: Colors.white, margin: const EdgeInsets.only(top: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((ad['image_url'] ?? '').toString().isNotEmpty) (ad['media_type'] == 'video'
                ? Container(width: 72, height: 72, decoration: BoxDecoration(color: const Color(0xFFE5F0E9), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.video_file_outlined, color: Color(0xFF174B3A), size: 32))
                : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(ad['image_url'].toString(), width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 72, height: 72, child: Icon(Icons.image_not_supported))))),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ad['title']?.toString() ?? 'Anuncio', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF174B3A), fontSize: 16)),
                Text(ad['advertiser_name']?.toString() ?? 'Sin anunciante'),
                Text(ad['advertiser_type'] == 'national' ? 'Nacional' : 'Local' + ((ad['city'] ?? '').toString().isEmpty ? '' : ' · ' + ad['city'].toString() + ', ' + (ad['province'] ?? '').toString()), style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Text(_stateLabel(state) + ' · Vence: ' + _date(ad['expires_at']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(seconds.toString() + ' segundos por aparición · ' + (ad['price_ars'] == null ? 'Precio pendiente' : '\$' + ad['price_ars'].toString() + ' ARS por aparición'), style: const TextStyle(fontSize: 12)),
              ])),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 5, children: [
              Text('Vistas: ' + (m['impression'] ?? 0).toString()),
              Text('Clics: ' + (m['click'] ?? 0).toString()),
              Text('WhatsApp: ' + (m['whatsapp_click'] ?? 0).toString()),
              Text('Web: ' + (m['website_click'] ?? 0).toString()),
            ]),
            const Divider(height: 18),
            Wrap(spacing: 2, runSpacing: 0, children: [
              TextButton.icon(onPressed: busy ? null : () => _edit(ad), icon: const Icon(Icons.edit_outlined), label: const Text('Editar')),
              if (state != 'active') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'active'), icon: const Icon(Icons.play_arrow), label: const Text('Activar / renovar')),
              if (state == 'active') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'paused'), icon: const Icon(Icons.pause), label: const Text('Pausar')),
              if (state != 'blocked') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'blocked'), icon: const Icon(Icons.block), label: const Text('Bloquear')),
              TextButton.icon(onPressed: busy ? null : () => _delete(ad), icon: const Icon(Icons.delete_outline), label: const Text('Eliminar')),
            ]),
          ])));
        }),
      ]),
  );

}
 + (((displaySeconds + 9) ~/ 10) * _rate!).toString() + ' ARS', style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF174B3A))),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(initialValue: status, decoration: const InputDecoration(labelText: 'Estado'), items: const [DropdownMenuItem(value: 'draft', child: Text('Borrador')), DropdownMenuItem(value: 'active', child: Text('Activo')), DropdownMenuItem(value: 'paused', child: Text('Pausado')), DropdownMenuItem(value: 'blocked', child: Text('Bloqueado'))], onChanged: (v) => refresh(() => status = v ?? 'draft')),
        ])))),
        actions: [
          TextButton(onPressed: uploading ? null : () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: uploading ? null : () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(ctx, {'title': title.text.trim(), 'body': body.text.trim(), 'advertiser_name': advertiser.text.trim(), 'advertiser_type': type, 'city': city.text.trim(), 'province': province.text.trim(), 'whatsapp': whatsapp.text.trim(), 'link_url': link.text.trim(), 'image_url': image, 'media_type': mediaType, 'duration_value': int.parse(duration.text), 'duration_unit': unit, 'display_seconds': displaySeconds, 'status': status});
          }, child: const Text('Guardar')),
        ],
      )),
    );

    for (final c in [title, body, advertiser, city, province, whatsapp, link, duration]) { c.dispose(); }
    if (data == null) return;
    setState(() => busy = true);
    try {
      final now = DateTime.now().toUtc();
      data['starts_at'] = now.toIso8601String();
      data['expires_at'] = _expires(now, data['duration_value'] as int, data['duration_unit'] as String).toIso8601String();
      data['active'] = data['status'] == 'active';
      if (ad == null) { await db.from('app_announcements').insert(data); }
      else { await db.from('app_announcements').update(data).eq('id', ad['id']); }
      message('Anuncio guardado.');
      await _load();
    } catch (e) { message('No se pudo guardar: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _status(Map<String, dynamic> ad, String status) async {
    if (status == 'active' && (_rate == null || _rate! <= 0)) { message('Configurá primero la tarifa por cada 10 segundos.'); return; }
    setState(() => busy = true);
    try {
      final patch = <String, dynamic>{'status': status, 'active': status == 'active'};
      if (status == 'active') {
        final now = DateTime.now().toUtc();
        final amount = (ad['duration_value'] as num?)?.toInt() ?? 7;
        final unit = ad['duration_unit']?.toString() ?? 'days';
        patch['starts_at'] = now.toIso8601String();
        patch['expires_at'] = _expires(now, amount, unit).toIso8601String();
      }
      await db.from('app_announcements').update(patch).eq('id', ad['id']);
      await _load();
    } catch (e) { message('No se pudo cambiar el estado: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _delete(Map<String, dynamic> ad) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Eliminar anuncio'),
      content: const Text('Esta acción no se puede deshacer.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'))],
    ));
    if (ok != true) return;
    setState(() => busy = true);
    try { await db.from('app_announcements').delete().eq('id', ad['id']); await _load(); message('Anuncio eliminado.'); }
    catch (e) { message('No se pudo eliminar: $e'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  String _state(Map<String, dynamic> ad) {
    final expiry = DateTime.tryParse(ad['expires_at']?.toString() ?? '');
    if (expiry != null && expiry.isBefore(DateTime.now())) return 'expired';
    return ad['status']?.toString() ?? ((ad['active'] == true) ? 'active' : 'paused');
  }
  String _stateLabel(String s) => switch (s) {'active' => 'Activo', 'paused' => 'Pausado', 'blocked' => 'Bloqueado', 'draft' => 'Borrador', 'expired' => 'Vencido', _ => s};
  String _date(dynamic v) { final d = DateTime.tryParse(v?.toString() ?? '')?.toLocal(); return d == null ? '—' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}'; }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF8F7F2),
    appBar: AppBar(title: const Text('Administración de anuncios'), backgroundColor: const Color(0xFFF8F7F2), foregroundColor: const Color(0xFF174B3A), actions: [IconButton(onPressed: busy ? null : _load, icon: const Icon(Icons.refresh))]),
    floatingActionButton: FloatingActionButton.extended(onPressed: busy ? null : () => _edit(), backgroundColor: const Color(0xFF174B3A), foregroundColor: Colors.white, icon: const Icon(Icons.add), label: const Text('Nuevo anuncio')),
    body: loading ? const Center(child: CircularProgressIndicator()) : error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _load, child: const Text('Reintentar'))])))
      : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Tarifa comercial', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF174B3A))),
          const SizedBox(height: 5),
          const Text('Precio en pesos por cada bloque de 10 segundos. El importe lo definís vos.'),
          const SizedBox(height: 10),
          TextField(controller: _rateController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ARS por cada 10 segundos', prefixText: '\$ ', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : _saveRate, child: const Text('Guardar tarifa'))),
          Text(_rate == null ? 'Sin tarifa: no se pueden activar anuncios.' : 'Tarifa configurada: \$' + _rate.toString() + ' ARS / 10 segundos', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]))),
        const SizedBox(height: 12),
        const Text('Campañas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF174B3A))),
        if (ads.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Todavía no hay anuncios cargados.')),
        ...ads.map((ad) {
          final id = ad['id'].toString();
          final state = _state(ad);
          final m = metrics[id] ?? const {};
          final seconds = (ad['display_seconds'] as num?)?.toInt() ?? 10;
          return Card(color: Colors.white, margin: const EdgeInsets.only(top: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ((ad['image_url'] ?? '').toString().isNotEmpty) (ad['media_type'] == 'video'
                ? Container(width: 72, height: 72, decoration: BoxDecoration(color: const Color(0xFFE5F0E9), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.video_file_outlined, color: Color(0xFF174B3A), size: 32))
                : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(ad['image_url'].toString(), width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 72, height: 72, child: Icon(Icons.image_not_supported))))),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ad['title']?.toString() ?? 'Anuncio', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF174B3A), fontSize: 16)),
                Text(ad['advertiser_name']?.toString() ?? 'Sin anunciante'),
                Text(ad['advertiser_type'] == 'national' ? 'Nacional' : 'Local' + ((ad['city'] ?? '').toString().isEmpty ? '' : ' · ' + ad['city'].toString() + ', ' + (ad['province'] ?? '').toString()), style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Text(_stateLabel(state) + ' · Vence: ' + _date(ad['expires_at']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(seconds.toString() + ' segundos por aparición · ' + (ad['price_ars'] == null ? 'Precio pendiente' : '\$' + ad['price_ars'].toString() + ' ARS por aparición'), style: const TextStyle(fontSize: 12)),
              ])),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 5, children: [
              Text('Vistas: ' + (m['impression'] ?? 0).toString()),
              Text('Clics: ' + (m['click'] ?? 0).toString()),
              Text('WhatsApp: ' + (m['whatsapp_click'] ?? 0).toString()),
              Text('Web: ' + (m['website_click'] ?? 0).toString()),
            ]),
            const Divider(height: 18),
            Wrap(spacing: 2, runSpacing: 0, children: [
              TextButton.icon(onPressed: busy ? null : () => _edit(ad), icon: const Icon(Icons.edit_outlined), label: const Text('Editar')),
              if (state != 'active') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'active'), icon: const Icon(Icons.play_arrow), label: const Text('Activar / renovar')),
              if (state == 'active') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'paused'), icon: const Icon(Icons.pause), label: const Text('Pausar')),
              if (state != 'blocked') TextButton.icon(onPressed: busy ? null : () => _status(ad, 'blocked'), icon: const Icon(Icons.block), label: const Text('Bloquear')),
              TextButton.icon(onPressed: busy ? null : () => _delete(ad), icon: const Icon(Icons.delete_outline), label: const Text('Eliminar')),
            ]),
          ])));
        }),
      ]),
  );

}
