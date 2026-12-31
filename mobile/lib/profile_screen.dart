import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'argentina_locations.dart';

const _forest = Color(0xFF174B3A);
const _emerald = Color(0xFF23845B);
const _mint = Color(0xFFE5F0E9);
const _cream = Color(0xFFF8F7F2);
const _ink = Color(0xFF24342D);
const _muted = Color(0xFF78847D);

class ProfileScreen extends StatefulWidget {
  final bool openAddPetOnStart;
  final VoidCallback? onAddPetFormOpened;
  const ProfileScreen({super.key, this.openAddPetOnStart = false, this.onAddPetFormOpened});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _client = Supabase.instance.client;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _provinceController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _uploadingAvatar = false;
  String? _avatarUrl;
  List<Map<String, dynamic>> _pets = [];

  @override
  void initState() {
    super.initState();
    _loadData();
    if (widget.openAddPetOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onAddPetFormOpened?.call();
        _addPet();
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _provinceController.dispose();
    super.dispose();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  Future<void> _loadData() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      final profile = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        _nameController.text = profile['full_name'] ?? '';
        _phoneController.text = profile['phone'] ?? '';
        _cityController.text = profile['city'] ?? '';
        _provinceController.text = profile['province'] ?? ''; 
        _avatarUrl = profile['avatar_url']?.toString();
      }

      final pets = await _client
          .from('pets')
          .select()
          .eq('owner_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        _pets = List<Map<String, dynamic>>.from(pets);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('No se pudieron cargar tus datos: $e');
    }
  }
  Future<void> _changeAvatar() async {
    final user = _client.auth.currentUser;
    if (user == null || _uploadingAvatar) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (image == null || !mounted) return;
      setState(() => _uploadingAvatar = true);

      final extension = image.name.split('.').last.toLowerCase();
      final safeExtension = ['jpg', 'jpeg', 'png', 'webp'].contains(extension)
          ? extension
          : 'jpg';
      final contentType = switch (safeExtension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final filePath =
          '${user.id}/profile_${DateTime.now().microsecondsSinceEpoch}.$safeExtension';

      await _client.storage.from('pet-photos').uploadBinary(
        filePath,
        await image.readAsBytes(),
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      final url = _client.storage.from('pet-photos').getPublicUrl(filePath);
      await _client.from('profiles').update({
        'avatar_url': url,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);

      if (!mounted) return;
      setState(() => _avatarUrl = url);
      _message('Foto de perfil actualizada.');
    } catch (error) {
      if (mounted) {
        _message('No se pudo actualizar la foto. Revisá los permisos de imágenes e intentá nuevamente.');
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _saveProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    setState(() => _saving = true);

    try {
      await _client.from('profiles').update({
        'full_name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'city': _cityController.text.trim(),
        'province': _provinceController.text.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);

      if (!mounted) return;
      _message('Perfil actualizado correctamente.');
    } catch (e) {
      if (!mounted) return;
      _message('No se pudo guardar el perfil. Revisá los datos e intentá nuevamente.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

Future<String> _uploadPetPhoto(XFile image, String userId) async {
  final extension = image.name.split('.').last.toLowerCase();
  final fileName = '${DateTime.now().microsecondsSinceEpoch}.$extension';
  final filePath = '$userId/$fileName';

  final contentType = switch (extension) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  await _client.storage.from('pet-photos').uploadBinary(
    filePath,
    await image.readAsBytes(),
    fileOptions: FileOptions(contentType: contentType),
  );

  return _client.storage.from('pet-photos').getPublicUrl(filePath);
}
  Future<void> _addPet({Map<String, dynamic>? pet}) async {
    final editing = pet != null;
    final name = TextEditingController(text: pet?['name']?.toString() ?? '');
    final breed = TextEditingController(text: pet?['breed']?.toString() ?? '');
    final description = TextEditingController(text: pet?['description']?.toString() ?? '');
    final birthDate = TextEditingController(text: ((pet?['birth_date']?.toString() ?? '').length >= 10 ? pet!['birth_date'].toString().substring(0, 10) : (pet?['birth_date']?.toString() ?? '')));
    final locality = TextEditingController(text: pet?['locality']?.toString() ?? '');
    final pedigreeInfo = TextEditingController(text: pet?['pedigree_info']?.toString() ?? '');
    final healthInfo = TextEditingController(text: pet?['health_info']?.toString() ?? '');
    final contactPhone = TextEditingController(text: pet?['contact_phone']?.toString() ?? '');
    String species = pet?['species']?.toString() ?? 'dog';
    String sex = pet?['sex']?.toString() ?? 'unknown';
    String province = pet?['province']?.toString() ?? '';
    String pedigree = pet?['has_pedigree'] == true ? 'Sí' : (pet?['has_pedigree'] == false ? 'No' : 'No informado');
    String vaccinated = pet?['vaccination_status']?.toString() ?? 'No informado';
    String dewormed = pet?['deworming_status']?.toString() ?? 'No informado';
    String neutered = pet?['neutered'] == true ? 'Sí' : (pet?['neutered'] == false ? 'No' : 'No informado');
    XFile? selectedImage;
    String? photoUrl = pet?['photo_url']?.toString();
    // NOVIO/A se habilita individualmente para cada mascota.
    bool matchEnabled = pet?['match_enabled'] == true;
    final formKey = GlobalKey<FormState>();

    Widget statusDropdown(String label, String value, ValueChanged<String> onChanged) =>
        DropdownButtonFormField<String>(
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: const ['No informado', 'Sí', 'No'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) onChanged(v); },
        );

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(editing ? 'Editar mascota' : 'Agregar mascota'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (selectedImage != null)
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(selectedImage!.path), width: 130, height: 130, fit: BoxFit.cover))
                  else if (photoUrl != null && photoUrl!.isNotEmpty)
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(photoUrl!, width: 130, height: 130, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.pets, size: 60)))
                  else
                    const CircleAvatar(radius: 55, child: Icon(Icons.pets, size: 45)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: () async {
                    final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
                    if (image != null) refresh(() => selectedImage = image);
                  }, icon: const Icon(Icons.photo_library_outlined), label: const Text('Elegir foto')),
                  const SizedBox(height: 12),
                  TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nombre *'), validator: (v) => v == null || v.trim().isEmpty ? 'Ingresá el nombre' : null),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(initialValue: species, decoration: const InputDecoration(labelText: 'Especie'), items: const [DropdownMenuItem(value: 'dog', child: Text('Perro')), DropdownMenuItem(value: 'cat', child: Text('Gato')), DropdownMenuItem(value: 'other', child: Text('Otro'))], onChanged: (v) { if (v != null) refresh(() => species = v); }),
                  const SizedBox(height: 10),
                  TextFormField(controller: breed, decoration: const InputDecoration(labelText: 'Raza')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(initialValue: sex, decoration: const InputDecoration(labelText: 'Sexo'), items: const [DropdownMenuItem(value: 'unknown', child: Text('No especificado')), DropdownMenuItem(value: 'female', child: Text('Hembra')), DropdownMenuItem(value: 'male', child: Text('Macho'))], onChanged: (v) { if (v != null) refresh(() => sex = v); }),
                  const SizedBox(height: 10),
                  TextFormField(controller: birthDate, decoration: const InputDecoration(labelText: 'Fecha de nacimiento (AAAA-MM-DD)', hintText: '2023-05-20')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(initialValue: province.isEmpty ? null : (argentinaProvinces.contains(province) ? province : null), decoration: const InputDecoration(labelText: 'Provincia'), items: argentinaProvinces.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) { if (v != null) refresh(() => province = v); }),
                  const SizedBox(height: 10),
                  TextFormField(controller: locality, decoration: const InputDecoration(labelText: 'Localidad')),
                  const SizedBox(height: 10),
                  const Divider(),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: matchEnabled,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Publicar esta mascota en NOVIO/A'),
                    subtitle: const Text('Solo se publica esta mascota. Las demás permanecen privadas hasta que las habilites individualmente.'),
                    onChanged: (value) => refresh(() => matchEnabled = value ?? false),
                  ),
                  const Divider(),
                  Align(alignment: Alignment.centerLeft, child: Text('Documentación y salud', style: Theme.of(context).textTheme.titleSmall)),
                  statusDropdown('¿Tiene pedigree?', pedigree, (v) => refresh(() => pedigree = v)),
                  const SizedBox(height: 8),
                  TextFormField(controller: pedigreeInfo, decoration: const InputDecoration(labelText: 'N° de pedigree / registro (opcional)')),
                  const SizedBox(height: 8),
                  statusDropdown('Vacunas', vaccinated, (v) => refresh(() => vaccinated = v)),
                  const SizedBox(height: 8),
                  statusDropdown('Desparasitación', dewormed, (v) => refresh(() => dewormed = v)),
                  const SizedBox(height: 8),
                  statusDropdown('¿Está castrado/a?', neutered, (v) => refresh(() => neutered = v)),
                  const SizedBox(height: 8),
                  TextFormField(controller: healthInfo, maxLines: 2, decoration: const InputDecoration(labelText: 'Información de salud / observaciones')),
                  const SizedBox(height: 8),
                  TextFormField(controller: contactPhone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Teléfono / WhatsApp de contacto (privado)')),
                  const SizedBox(height: 8),
                  TextFormField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'Descripción y qué buscás para tu mascota')),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              DateTime? date;
              if (birthDate.text.trim().isNotEmpty) {
                date = DateTime.tryParse(birthDate.text.trim());
                if (date == null) { _message('La fecha debe tener formato AAAA-MM-DD.'); return; }
              }
              final user = _client.auth.currentUser;
              if (user == null) { _message('Iniciá sesión para publicar.'); return; }
              try {
                if (selectedImage != null) photoUrl = await _uploadPetPhoto(selectedImage!, user.id);
                final data = <String, dynamic>{
                  'name': name.text.trim(), 'photo_url': photoUrl, 'species': species,
                  'breed': breed.text.trim().isEmpty ? null : breed.text.trim(), 'sex': sex,
                  'birth_date': date?.toIso8601String().split('T').first,
                  'description': description.text.trim().isEmpty ? null : description.text.trim(),
                  'province': province.isEmpty ? null : province,
                  'locality': locality.text.trim().isEmpty ? null : locality.text.trim(),
                  'has_pedigree': pedigree == 'No informado' ? null : pedigree == 'Sí',
                  'pedigree_info': pedigreeInfo.text.trim().isEmpty ? null : pedigreeInfo.text.trim(),
                  'vaccination_status': vaccinated, 'deworming_status': dewormed,
                  'neutered': neutered == 'No informado' ? null : neutered == 'Sí',
                  'health_info': healthInfo.text.trim().isEmpty ? null : healthInfo.text.trim(),
                  'contact_phone': contactPhone.text.trim().isEmpty ? null : contactPhone.text.trim(),
                  'match_enabled': matchEnabled,
                };
                if (editing) {
                  final updated = await _client
                      .from('pets')
                      .update(data)
                      .eq('id', pet['id'])
                      .eq('owner_id', user.id)
                      .select('id')
                      .maybeSingle();
                  if (updated == null) {
                    throw Exception(
                      'No se modificó ningún registro. Verificá que la mascota siga perteneciendo a tu cuenta y que tengas permiso para editarla.',
                    );
                  }
                } else {
                  await _client
                      .from('pets')
                      .insert({'owner_id': user.id, ...data})
                      .select('id')
                      .single();
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (e) {
                if (mounted) {
                  _message('No se pudo guardar la mascota: ${e.toString()}');
                }
              }
            }, child: Text(editing ? 'Guardar cambios' : 'Publicar mascota')),
          ],
        ),
      ),
    );

    // showDialog completes as soon as pop starts, not when its reverse
    // transition has removed the TextFormFields from the widget tree.
    // Keep their controllers alive until the dialog is fully dismissed.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final c in [
      name,
      breed,
      description,
      birthDate,
      locality,
      pedigreeInfo,
      healthInfo,
      contactPhone,
    ]) {
      c.dispose();
    }
    if (saved == true) {
      await _loadData();
      if (mounted) _message(editing ? 'Mascota actualizada.' : 'Mascota publicada correctamente.');
    }
  }

  Future<void> _deletePet(String petId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar mascota'),
        content: const Text(
          '¿Querés eliminar esta mascota?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _client.from('pets').delete().eq('id', petId).eq('owner_id', _client.auth.currentUser!.id);
      await _loadData();
      if (mounted) _message('Mascota eliminada.');
    } catch (e) {
      if (mounted) _message('No se pudo eliminar la mascota: $e');
    }
  }

  String _speciesName(String? species) {
    switch (species) {
      case 'dog':
        return 'Perro';
      case 'cat':
        return 'Gato';
      default:
        return 'Otro';
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: _cream,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Future<void> _removeUserPetPhotos(String userId) async {
    final bucket = _client.storage.from('pet-photos');

    Future<void> removeFolder(String folderPath) async {
      final filePaths = <String>[];
      var offset = 0;
      while (true) {
        final entries = await bucket.list(
          path: folderPath,
          searchOptions: SearchOptions(limit: 1000, offset: offset),
        );
        for (final entry in entries) {
          final objectPath = '$folderPath/${entry.name}';
          if (entry.id == null) {
            await removeFolder(objectPath);
          } else {
            filePaths.add(objectPath);
          }
        }
        if (entries.length < 1000) break;
        offset += entries.length;
      }

      for (var start = 0; start < filePaths.length; start += 1000) {
        final end = start + 1000 < filePaths.length
            ? start + 1000
            : filePaths.length;
        await bucket.remove(filePaths.sublist(start, end));
      }
    }

    await removeFolder(userId);
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar cuenta'),
        content: const Text(
          'Esta acción es permanente. Se eliminarán tu cuenta y los datos asociados. '
          'No podrás recuperar el acceso ni tus publicaciones. ¿Querés continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar definitivamente'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw Exception('No hay una sesión activa.');

      // Remove the user's pet, adoption, and lost/found photos recursively.
      try {
        await _removeUserPetPhotos(user.id);
      } catch (_) {
        // Account deletion must remain available even if an old media object
        // cannot be removed; the database deletion is still authoritative.
      }

      await _client.rpc('delete_my_account');
      await _client.auth.signOut(scope: SignOutScope.local);
      if (!mounted) return;
      _message('Tu cuenta fue eliminada correctamente.');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.message.contains('admin_account')) {
        _message('Las cuentas administradoras deben solicitar la baja al soporte.');
      } else {
        _message('No se pudo eliminar la cuenta: ${error.message}');
      }
    } catch (error) {
      if (!mounted) return;
      _message('No se pudo eliminar la cuenta. Contactá a petconecta7@gmail.com. ${error}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _manageBlockedUsers() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      final rows = await _client
          .from('user_blocks')
          .select('blocked_id,created_at')
          .eq('blocker_id', user.id)
          .order('created_at', ascending: false);
      if (!mounted) return;
      final blockedUsers = List<Map<String, dynamic>>.from(rows);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refreshDialog) => AlertDialog(
            title: const Text('Usuarios bloqueados'),
            content: SizedBox(
              width: 420,
              height: 300,
              child: blockedUsers.isEmpty
                  ? const Center(
                      child: Text('Todavía no bloqueaste a ningún usuario.'),
                    )
                  : ListView.separated(
                      itemCount: blockedUsers.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final blockedId =
                            blockedUsers[index]['blocked_id'].toString();
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Usuario bloqueado #${blockedId.substring(0, 8)}',
                          ),
                          trailing: TextButton(
                            onPressed: () async {
                              try {
                                await _client
                                    .from('user_blocks')
                                    .delete()
                                    .eq('blocker_id', user.id)
                                    .eq('blocked_id', blockedId);
                                refreshDialog(() {
                                  blockedUsers.removeAt(index);
                                });
                              } catch (error) {
                                if (dialogContext.mounted) {
                                  ScaffoldMessenger.of(dialogContext)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'No se pudo desbloquear: $error',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: const Text('Desbloquear'),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        _message('No se pudieron cargar los bloqueos: $error');
      }
    }
  }

  Future<void> _openTerms() async {
    final uri = Uri.parse(
      'https://gomezdiegomanu-del.github.io/Pet-Conecta/terms.html',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openPrivacyPolicy() async {
    final uri = Uri.parse(
      'https://gomezdiegomanu-del.github.io/Pet-Conecta/privacy.html',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _emerald),
      );
    }

    return Container(
      color: _cream,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _forest,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: _mint,
                        backgroundImage: _avatarUrl != null && _avatarUrl!.isNotEmpty
                            ? NetworkImage(_avatarUrl!)
                            : null,
                        child: _avatarUrl == null || _avatarUrl!.isEmpty
                            ? const Icon(Icons.person_rounded, size: 48, color: _forest)
                            : null,
                      ),
                      Material(
                        color: _emerald,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _uploadingAvatar ? null : _changeAvatar,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: _uploadingAvatar
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.camera_alt_outlined,
                                    size: 17, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: _uploadingAvatar ? null : _changeAvatar,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                    label: Text(_uploadingAvatar ? 'Subiendo foto...' : 'Cambiar foto'),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _nameController.text.isEmpty
                        ? 'Mi perfil'
                        : _nameController.text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Tu espacio en PET CONECTA',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Mis datos personales',
              style: TextStyle(
                color: _forest,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            _field('Nombre completo', _nameController),
            _field(
              'Teléfono',
              _phoneController,
              keyboardType: TextInputType.phone,
            ),
            _field('Ciudad', _cityController),
            DropdownButtonFormField<String>(
              initialValue: argentinaProvinces.contains(_provinceController.text)
                  ? _provinceController.text
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Provincia',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.map_outlined),
              ),
              items: argentinaProvinces
                  .map((province) => DropdownMenuItem(
                        value: province,
                        child: Text(province),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _provinceController.text = value);
                }
              },
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: _forest,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  _saving ? 'Guardando...' : 'Guardar mis datos',
                ),
              ),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Mis mascotas',
                  style: TextStyle(
                    color: _forest,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                FilledButton.icon(
                  onPressed: _addPet,
                  style: FilledButton.styleFrom(
                    backgroundColor: _emerald,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_pets.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.pets_rounded,
                      size: 42,
                      color: _muted,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Todavía no registraste mascotas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Agregá tu primera mascota para comenzar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _ink),
                    ),
                  ],
                ),
              )
            else
              ..._pets.map((pet) {
                return InkWell(
  onTap: () => _addPet(pet: pet),
  borderRadius: BorderRadius.circular(18),
  child: Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
  radius: 25,
  backgroundColor: _mint,
  backgroundImage: pet['photo_url'] != null &&
          pet['photo_url'].toString().isNotEmpty
      ? NetworkImage(pet['photo_url'].toString())
      : null,
  child: pet['photo_url'] == null ||
          pet['photo_url'].toString().isEmpty
      ? const Icon(
          Icons.pets_rounded,
          color: _forest,
        )
      : null,
),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pet['name'] ?? 'Mascota',
                              style: const TextStyle(
                                color: _forest,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_speciesName(pet['species'])}'
                              '${pet['breed'] == null ? '' : ', ${pet['breed']}'}',
                              style: const TextStyle(color: _muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Eliminar mascota',
                        onPressed: () =>
                            _deletePet(pet['id'].toString()),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                  ),
                ),
                );
              }),
            const SizedBox(height: 26),
            const Divider(),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openPrivacyPolicy,
                icon: const Icon(Icons.privacy_tip_outlined),
                label: const Text('Política de privacidad'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openTerms,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Términos y normas de la comunidad'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _manageBlockedUsers,
                icon: const Icon(Icons.block_outlined),
                label: const Text('Administrar usuarios bloqueados'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : _deleteAccount,
                icon: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                label: const Text(
                  'Eliminar mi cuenta y mis datos',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}