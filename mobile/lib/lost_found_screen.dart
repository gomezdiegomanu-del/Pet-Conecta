import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'argentina_locations.dart';
import 'content_moderation.dart';

const _lfForest = Color(0xFF174B3A);
const _lfEmerald = Color(0xFF23845B);
const _lfMint = Color(0xFFE5F0E9);
const _lfCream = Color(0xFFF8F7F2);
const _lfInk = Color(0xFF24342D);
const _lfMuted = Color(0xFF78847D);

class LostFoundScreen extends StatefulWidget {
  const LostFoundScreen({super.key});

  @override
  State<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends State<LostFoundScreen> {
  final _client = Supabase.instance.client;
  final _picker = ImagePicker();
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _reports = [];
  bool _loading = true;
  String _typeFilter = 'all';
  String _speciesFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _loadReports() async {
    setState(() => _loading = true);
    try {
      final user = _client.auth.currentUser;
      final blockedRows = user == null
          ? <dynamic>[]
          : await _client
              .from('user_blocks')
              .select('blocked_id')
              .eq('blocker_id', user.id);
      final blockedIds =
          blockedRows.map((row) => row['blocked_id'].toString()).toSet();
      final rows = await _client
          .from('lost_found_reports')
          .select()
          .neq('status', 'reunited')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _reports = List<Map<String, dynamic>>.from(rows)
            .where((item) =>
                !blockedIds.contains(item['reporter_id']?.toString()))
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('No se pudieron cargar los avisos: $error');
    }
  }

  List<Map<String, dynamic>> get _filteredReports {
    final query = _searchController.text.trim().toLowerCase();
    return _reports.where((report) {
      final typeOk = _typeFilter == 'all' || report['report_type'] == _typeFilter;
      final speciesOk = _speciesFilter == 'all' || report['species'] == _speciesFilter;
      final text = '${report['pet_name'] ?? ''} ${report['breed'] ?? ''} ${report['neighborhood'] ?? ''} ${report['city'] ?? ''} ${report['province'] ?? ''}'.toLowerCase();
      return typeOk && speciesOk && (query.isEmpty || text.contains(query));
    }).toList();
  }

  Future<XFile?> _pickPhoto() async {
    return _picker.pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
  }

  Future<String> _uploadPhoto(XFile photo, String userId) async {
    final extension = photo.name.split('.').last.toLowerCase();
    final fileName = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final path = '$userId/lost-found/$fileName';
    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    await _client.storage.from('pet-photos').uploadBinary(
      path,
      await photo.readAsBytes(),
      fileOptions: FileOptions(contentType: contentType),
    );
    return _client.storage.from('pet-photos').getPublicUrl(path);
  }

  Future<void> _openPublishForm() async {
    if (_client.auth.currentUser == null) {
      _message('Iniciá sesión para publicar un aviso.');
      return;
    }
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController();
    final breed = TextEditingController();
    final neighborhood = TextEditingController();
    final city = TextEditingController();
    String? province;
    final phone = TextEditingController();
    final description = TextEditingController();
    String reportType = 'lost';
    String species = 'dog';
    DateTime reportDate = DateTime.now();
    XFile? photo;
    bool saving = false;
    bool published = false;

    try {
      await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _lfCream,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(left: 20, right: 20, top: 18, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(8)))),
                  const SizedBox(height: 18),
                  const Text('Publicar un aviso', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _lfForest)),
                  const SizedBox(height: 6),
                  const Text('Compartí información clara para ayudar a encontrarla.', style: TextStyle(color: _lfMuted)),
                  const SizedBox(height: 18),
                  const Text('Tipo de aviso', style: TextStyle(fontWeight: FontWeight.w700, color: _lfInk)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'lost', label: Text('Perdida'), icon: Icon(Icons.search_rounded)),
                      ButtonSegment(value: 'found', label: Text('Encontrada'), icon: Icon(Icons.pets_rounded)),
                    ],
                    selected: {reportType},
                    onSelectionChanged: (value) => setSheetState(() => reportType = value.first),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: species,
                    decoration: const InputDecoration(labelText: 'Especie', border: OutlineInputBorder()),
                    items: const [DropdownMenuItem(value: 'dog', child: Text('Perro')), DropdownMenuItem(value: 'cat', child: Text('Gato')), DropdownMenuItem(value: 'other', child: Text('Otro'))],
                    onChanged: (value) => setSheetState(() => species = value ?? 'dog'),
                  ),
                  const SizedBox(height: 12),
                  _field(name, 'Nombre de la mascota (si lo sabés)', required: false),
                  const SizedBox(height: 12),
                  _field(breed, 'Raza o características', required: true),
                  const SizedBox(height: 12),
                  _field(neighborhood, 'Barrio o zona', required: true),
                  const SizedBox(height: 12),
                  _field(city, 'Ciudad', required: true),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: province,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Provincia', border: OutlineInputBorder()),
                    items: argentinaProvinces.map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(),
                    onChanged: (value) => setSheetState(() => province = value),
                    validator: (value) => value == null ? 'Elegí una provincia' : null,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: reportDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                        helpText: reportType == 'lost' ? '¿Cuándo se perdió?' : '¿Cuándo fue encontrada?',
                      );
                      if (picked != null && sheetContext.mounted) {
                        setSheetState(() => reportDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('Fecha: ${reportDate.day.toString().padLeft(2, '0')}/${reportDate.month.toString().padLeft(2, '0')}/${reportDate.year}'),
                  ),
                  const SizedBox(height: 12),
                  _field(phone, 'WhatsApp de contacto (con código de país)', required: true, phone: true),
                  const SizedBox(height: 12),
                  _field(description, 'Señas particulares, lugar y detalles', required: true, lines: 4),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final selected = await _pickPhoto();
                      if (selected != null && sheetContext.mounted) {
                        setSheetState(() => photo = selected);
                      }
                    },
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(photo == null ? 'Agregar foto (recomendado)' : 'Cambiar foto'),
                  ),
                  if (photo != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(photo!.path), height: 150, width: double.infinity, fit: BoxFit.cover)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: saving ? null : () async {
                        if (!formKey.currentState!.validate()) return;
                        setSheetState(() => saving = true);
                        try {
                          final user = _client.auth.currentUser!;
                          String? photoUrl;
                          if (photo != null) photoUrl = await _uploadPhoto(photo!, user.id);
                          await _client.from('lost_found_reports').insert({
                            'reporter_id': user.id,
                            'report_type': reportType,
                            'species': species,
                            'pet_name': name.text.trim().isEmpty ? null : name.text.trim(),
                            'breed': breed.text.trim(),
                            'neighborhood': neighborhood.text.trim(),
                            'city': city.text.trim(),
                            'province': province ?? '',
                            'contact_phone': phone.text.trim(),
                            'description': description.text.trim(),
                            'photo_url': photoUrl,
                            'event_date': reportDate.toIso8601String().split('T').first,
                            'status': 'active',
                          });
                          published = true;
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                        } catch (error) {
                          if (sheetContext.mounted) {
                            setSheetState(() => saving = false);
                            _message('No se pudo publicar el aviso: $error');
                          }
                        }
                      },
                      child: Text(saving ? 'Publicando...' : 'Publicar aviso'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      );
    } finally {
      name.dispose();
      breed.dispose();
      neighborhood.dispose();
      city.dispose();
      phone.dispose();
      description.dispose();
    }
    if (published && mounted) {
      _message('Aviso publicado correctamente.');
      await _loadReports();
    }
  }

  Widget _field(TextEditingController controller, String label, {bool required = true, bool phone = false, int lines = 1}) {
    return TextFormField(
      controller: controller,
      maxLines: lines,
      keyboardType: phone ? TextInputType.phone : TextInputType.text,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), alignLabelWithHint: lines > 1),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return 'Completá este campo';
        if (phone && text.replaceAll(RegExp(r'\D'), '').length < 10) return 'Ingresá un WhatsApp válido';
        return null;
      },
    );
  }

  Future<void> _editReport(Map<String, dynamic> report) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: report['pet_name']?.toString() ?? '');
    final breed = TextEditingController(text: report['breed']?.toString() ?? '');
    final neighborhood = TextEditingController(text: report['neighborhood']?.toString() ?? '');
    final city = TextEditingController(text: report['city']?.toString() ?? '');
    final phone = TextEditingController(text: report['contact_phone']?.toString() ?? '');
    final description = TextEditingController(text: report['description']?.toString() ?? '');
    final date = TextEditingController(text: report['event_date']?.toString().split('T').first ?? '');
    String type = report['report_type']?.toString() ?? 'lost';
    String species = report['species']?.toString() ?? 'dog';
    String? province = report['province']?.toString();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            title: const Text('Editar aviso'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Tipo de aviso'),
                      items: const [
                        DropdownMenuItem(value: 'lost', child: Text('Mascota perdida')),
                        DropdownMenuItem(value: 'found', child: Text('Mascota encontrada')),
                      ],
                      onChanged: (v) { if (v != null) refresh(() => type = v); },
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: species,
                      decoration: const InputDecoration(labelText: 'Especie'),
                      items: const [
                        DropdownMenuItem(value: 'dog', child: Text('Perro')),
                        DropdownMenuItem(value: 'cat', child: Text('Gato')),
                        DropdownMenuItem(value: 'other', child: Text('Otro')),
                      ],
                      onChanged: (v) { if (v != null) refresh(() => species = v); },
                    ),
                    _field(name, 'Nombre de la mascota', required: false),
                    _field(breed, 'Raza o características'),
                    _field(neighborhood, 'Barrio o zona'),
                    _field(city, 'Ciudad'),
                    DropdownButtonFormField<String>(
                      initialValue: argentinaProvinces.contains(province) ? province : null,
                      decoration: const InputDecoration(labelText: 'Provincia'),
                      items: argentinaProvinces.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                      onChanged: (v) => refresh(() => province = v),
                      validator: (v) => v == null ? 'Elegí una provincia' : null,
                    ),
                    _field(date, 'Fecha del hecho (AAAA-MM-DD)'),
                    _field(phone, 'WhatsApp de contacto', phone: true),
                    _field(description, 'Descripción', lines: 4),
                  ]),
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                if (DateTime.tryParse(date.text.trim()) == null) {
                  _message('La fecha debe tener el formato AAAA-MM-DD.');
                  return;
                }
                try {
                  await _client.from('lost_found_reports').update({
                    'report_type': type,
                    'species': species,
                    'pet_name': name.text.trim().isEmpty ? null : name.text.trim(),
                    'breed': breed.text.trim(),
                    'neighborhood': neighborhood.text.trim(),
                    'city': city.text.trim(),
                    'province': province,
                    'contact_phone': phone.text.trim(),
                    'description': description.text.trim(),
                    'event_date': date.text.trim(),
                  }).eq('id', report['id']).eq('reporter_id', _client.auth.currentUser!.id);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (error) {
                  _message('No se pudo actualizar el aviso: $error');
                }
              }, child: const Text('Guardar cambios')),
            ],
          ),
        ),
      );
      if (saved == true) {
        _message('Aviso actualizado.');
        await _loadReports();
      }
    } finally {
      name.dispose(); breed.dispose(); neighborhood.dispose(); city.dispose();
      phone.dispose(); description.dispose(); date.dispose();
    }
  }

  Future<void> _deleteReport(Map<String, dynamic> report) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar aviso'),
        content: const Text('¿Querés eliminar este aviso? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _client.from('lost_found_reports').delete()
          .eq('id', report['id'])
          .eq('reporter_id', _client.auth.currentUser!.id);
      _message('Aviso eliminado.');
      await _loadReports();
    } catch (error) {
      _message('No se pudo eliminar el aviso: $error');
    }
  }

  Future<void> _contact(Map<String, dynamic> report) async {
    final phone = report['contact_phone']?.toString() ?? '';
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      _message('Este aviso no tiene un WhatsApp válido.');
      return;
    }
    final pet = report['pet_name']?.toString().trim();
    final type = report['report_type'] == 'lost' ? 'la mascota perdida' : 'la mascota encontrada';
    final message = Uri.encodeComponent('Hola, vi tu aviso de PET CONECTA sobre $type${pet == null || pet.isEmpty ? '' : ' ($pet)'}. Quisiera ayudarte/consultarte.');
    final uri = Uri.parse('https://wa.me/$digits?text=$message');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _message('No se pudo abrir WhatsApp.');
  }

  Future<void> _markReunited(Map<String, dynamic> report) async {
    try {
      await _client.from('lost_found_reports').update({'status': 'reunited'}).eq('id', report['id']);
      _message('¡Qué alegría! Aviso marcado como resuelto.');
      await _loadReports();
    } catch (error) {
      _message('No se pudo actualizar el aviso. Intentá nuevamente.');
    }
  }

  String _speciesLabel(String? value) => switch (value) {'dog' => 'Perro', 'cat' => 'Gato', _ => 'Otro'};

  @override
  Widget build(BuildContext context) {
    final reports = _filteredReports;
    return Scaffold(
      backgroundColor: _lfCream,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openPublishForm,
        backgroundColor: _lfForest,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Publicar aviso'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadReports,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [_lfForest, _lfEmerald]), borderRadius: BorderRadius.circular(24)),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.pets_rounded, color: Colors.white, size: 30),
                SizedBox(height: 12),
                Text('Ayudemos a que vuelvan a casa', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('Publicá o buscá avisos de mascotas perdidas y encontradas en tu zona.', style: TextStyle(color: Colors.white, height: 1.45)),
              ]),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: 'Buscar por nombre, barrio o ciudad', prefixIcon: const Icon(Icons.search), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _typeFilter,
              decoration: const InputDecoration(labelText: 'Tipo de aviso', filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
              items: const [DropdownMenuItem(value: 'all', child: Text('Todos')), DropdownMenuItem(value: 'lost', child: Text('Mascotas perdidas')), DropdownMenuItem(value: 'found', child: Text('Mascotas encontradas'))],
              onChanged: (value) => setState(() => _typeFilter = value ?? 'all'),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'all', label: Text('Todas')), ButtonSegment(value: 'dog', label: Text('Perros')), ButtonSegment(value: 'cat', label: Text('Gatos'))],
              selected: {_speciesFilter},
              onSelectionChanged: (value) => setState(() => _speciesFilter = value.first),
            ),
            const SizedBox(height: 16),
            if (_loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
            else if (reports.isEmpty) Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: const Column(children: [Icon(Icons.search_off_rounded, size: 36, color: _lfMuted), SizedBox(height: 8), Text('Todavía no hay avisos para mostrar', style: TextStyle(fontWeight: FontWeight.w700, color: _lfInk)), SizedBox(height: 4), Text('Podés publicar el primero y ayudar a la comunidad.', textAlign: TextAlign.center, style: TextStyle(color: _lfMuted))]))
            else ...reports.map(_reportCard),
          ],
        ),
      ),
    );
  }

  Widget _reportCard(Map<String, dynamic> report) {
    final isLost = report['report_type'] == 'lost';
    final isOwner = report['reporter_id'] == _client.auth.currentUser?.id;
    final photoUrl = report['photo_url']?.toString();
    final petName = report['pet_name']?.toString().trim();
    final location = [report['neighborhood'], report['city'], report['province']].where((v) => v != null && v.toString().isNotEmpty).join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .04), blurRadius: 12, offset: const Offset(0, 4))]),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (photoUrl != null && photoUrl.isNotEmpty) Image.network(photoUrl, height: 190, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 120, color: _lfMint, child: const Icon(Icons.pets, size: 42, color: _lfForest)))
        else Container(height: 110, width: double.infinity, color: _lfMint, child: const Icon(Icons.pets_rounded, size: 42, color: _lfForest)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: isLost ? const Color(0xFFFFE8E4) : _lfMint, borderRadius: BorderRadius.circular(20)), child: Text(isLost ? 'MASCOTA PERDIDA' : 'MASCOTA ENCONTRADA', style: TextStyle(color: isLost ? const Color(0xFF9B3B2D) : _lfForest, fontSize: 10, fontWeight: FontWeight.w800))),
              const Spacer(),
              Text(_speciesLabel(report['species']?.toString()), style: const TextStyle(color: _lfMuted, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 9),
            Text(petName == null || petName.isEmpty ? _speciesLabel(report['species']?.toString()) : petName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _lfInk)),
            if ((report['breed'] ?? '').toString().isNotEmpty) Text(report['breed'].toString(), style: const TextStyle(color: _lfMuted)),
            const SizedBox(height: 8),
            Row(children: [const Icon(Icons.location_on_outlined, size: 17, color: _lfEmerald), const SizedBox(width: 4), Expanded(child: Text(location.isEmpty ? 'Ubicación no especificada' : location, style: const TextStyle(color: _lfInk)))]),
            const SizedBox(height: 8),
            Text(report['description']?.toString() ?? '', maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _lfMuted, height: 1.4)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => _contact(report), icon: const Icon(Icons.chat_rounded), label: const Text('Contactar'), style: FilledButton.styleFrom(backgroundColor: _lfForest, foregroundColor: Colors.white))),
              if (isOwner) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: () => _markReunited(report), tooltip: 'Marcar como resuelta', icon: const Icon(Icons.check_circle_outline)),
              ] else
                contentModerationMenu(
                  context: context,
                  client: _client,
                  contentType: 'lost_found_reports',
                  contentId: report['id'].toString(),
                  contentLabel: 'este aviso de mascota',
                  onBlocked: () { _loadReports(); },
                ),
            ]),
            if (isOwner) ...[
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: () => _editReport(report),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar aviso'),
                )),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(
                  onPressed: () => _deleteReport(report),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar'),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                )),
              ]),
              const Padding(padding: EdgeInsets.only(top: 5), child: Text('Sos quien publicó este aviso. Podés editarlo, eliminarlo o marcarlo como resuelto.', style: TextStyle(fontSize: 11, color: _lfMuted))),
            ],
          ]),
        ),
      ]),
    );
  }
}
