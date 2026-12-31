import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'argentina_locations.dart';
import 'content_moderation.dart';

const _businessGreen = Color(0xFF174B3A);
const _businessEmerald = Color(0xFF23845B);
const _businessMint = Color(0xFFE5F0E9);
const _businessMuted = Color(0xFF78847D);

class BusinessDirectoryScreen extends StatefulWidget {
  final String? category;
  final bool servicesMode;
  const BusinessDirectoryScreen(
      {super.key, this.category, this.servicesMode = false});

  @override
  State<BusinessDirectoryScreen> createState() =>
      _BusinessDirectoryScreenState();
}

class _BusinessDirectoryScreenState extends State<BusinessDirectoryScreen> with WidgetsBindingObserver {
  final _db = Supabase.instance.client;
  final _search = TextEditingController();
  final _locationSearch = TextEditingController();
  final _hoursSearch = TextEditingController();
  final _serviceSearch = TextEditingController();
  String _locationFilter = '';
  String _hoursFilter = '';
  String _serviceFilter = '';
  List<Map<String, dynamic>> _businesses = [];
  final Map<String, List<Map<String, dynamic>>> _servicesByBusiness = {};
  final Map<String, Map<String, dynamic>> _subscriptionByBusiness = {};
  final Map<String, List<Map<String, dynamic>>> _promotionsByBusiness = {};
  bool _loading = true;
  String? _error;

  String get _title => widget.category == 'pet_shop'
      ? 'PET SHOP'
      : widget.servicesMode
          ? 'Servicios para mascotas'
          : 'Veterinarias';

  List<String> get _categories => widget.category != null
      ? [widget.category!]
      : widget.servicesMode
          ? [
              'grooming',
              'walker',
              'boarding',
              'trainer',
              'transport',
              'shelter',
              'other'
            ]
          : ['veterinary'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    _locationSearch.dispose();
    _hoursSearch.dispose();
    _serviceSearch.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      // Las políticas RLS del directorio requieren una sesión autenticada.
      final user = _db.auth.currentUser;
      if (user == null) {
        throw const AuthException(
          'Tu sesión no está activa. Cerrá sesión e ingresá nuevamente.',
        );
      }

      final blockedRows = await _db
          .from('user_blocks')
          .select('blocked_id')
          .eq('blocker_id', user.id);
      final blockedIds =
          blockedRows.map((row) => row['blocked_id'].toString()).toSet();
      final rows = await _db
          .from('businesses')
          .select(
            'id,owner_id,parent_business_id,name,category,description,email,phone,whatsapp,address,city,province,locality,instagram,website,opening_hours,services,matricula,matricula_consejo,matricula_provincia,status,created_at',
          )
          .inFilter('category', _categories)
          .order('name');

      final businessRows = List<Map<String, dynamic>>.from(rows)
          .where((business) =>
              !blockedIds.contains(business['owner_id']?.toString()))
          .toList();
      final ids = businessRows.map((b) => b['id'].toString()).toList();
      final grouped = <String, List<Map<String, dynamic>>>{};
      final subscriptions = <String, Map<String, dynamic>>{};
      final promotions = <String, List<Map<String, dynamic>>>{};
      if (ids.isNotEmpty) {
        try {
          final publicPlanRows = await _db.rpc('public_business_plan_status', params: {
            'p_business_ids': ids,
          });
          for (final row in publicPlanRows) {
            final item = Map<String, dynamic>.from(row);
            subscriptions[item['business_id'].toString()] = item;
          }
          final subscriptionRows = await _db
              .from('commercial_subscriptions')
              .select('business_id,plan_code,status,due_on,amount_ars,pending_plan_code,pending_amount_ars')
              .inFilter('business_id', ids);
          for (final row in subscriptionRows) {
            final item = Map<String, dynamic>.from(row);
            subscriptions[item['business_id'].toString()] = item;
          }
        } catch (_) {
          // El directorio sigue disponible si no hay una suscripción creada.
        }
        try {
          final promotionRows = await _db
              .from('business_promotions')
              .select('id,business_id,title,description,image_url,starts_at,ends_at,status')
              .inFilter('business_id', ids)
              .inFilter('status', ['active', 'scheduled'])
              .order('starts_at');
          for (final row in promotionRows) {
            final item = Map<String, dynamic>.from(row);
            (promotions[item['business_id'].toString()] ??= []).add(item);
          }
        } catch (_) {
          // La ficha sigue disponible si no tiene promociones.
        }
        try {
          await _db.rpc('record_business_analytics_events', params: {
            'p_business_ids': ids,
            'p_event_type': 'impression',
          });
        } catch (_) {}
      }
      businessRows.sort((a, b) {
        final localityA = [a['province'], a['city'], a['locality']].whereType<Object>().join(' ').toLowerCase();
        final localityB = [b['province'], b['city'], b['locality']].whereType<Object>().join(' ').toLowerCase();
        final localityOrder = localityA.compareTo(localityB);
        if (localityOrder != 0) return localityOrder;
        final rankA = _businessPlanRank(subscriptions[a['id'].toString()]);
        final rankB = _businessPlanRank(subscriptions[b['id'].toString()]);
        if (rankA != rankB) return rankB.compareTo(rankA);
        return (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString());
      });

      // Los servicios son complementarios: si falla su consulta, el
      // directorio principal igualmente debe mostrarse.
      if (ids.isNotEmpty) {
        try {
          final serviceRows = await _db
              .from('business_services')
              .select('id,business_id,title,description,price_from,active')
              .inFilter('business_id', ids)
              .eq('active', true)
              .order('title');

          for (final row in serviceRows) {
            final item = Map<String, dynamic>.from(row);
            (grouped[item['business_id'].toString()] ??= []).add(item);
          }
        } catch (_) {
          // Se conserva la lista de establecimientos aunque no cargue
          // el detalle de servicios.
        }
      }

      if (!mounted) return;
      setState(() {
        _businesses = businessRows;
        _servicesByBusiness
          ..clear()
          ..addAll(grouped);
        _subscriptionByBusiness
          ..clear()
          ..addAll(subscriptions);
        _promotionsByBusiness
          ..clear()
          ..addAll(promotions);
        _loading = false;
        _error = null;
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No se pudo conectar con el directorio de PET CONECTA: $error';
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.text.trim().toLowerCase();
    final location = _locationFilter.trim().toLowerCase();
    final hours = _hoursFilter.trim().toLowerCase();
    final service = _serviceFilter.trim().toLowerCase();
    return _businesses.where((b) {
      final detailedServices = (_servicesByBusiness[b['id'].toString()] ?? [])
          .map((item) => '${item['title'] ?? ''} ${item['description'] ?? ''}')
          .join(' ');
      final searchable = [
        b['name'], b['description'], b['city'], b['province'],
        b['locality'], b['address'], b['services'], b['opening_hours'],
        detailedServices,
      ].whereType<Object>().join(' ').toLowerCase();
      final businessLocation = [
        b['city'], b['province'], b['locality'], b['address'],
      ].whereType<Object>().join(' ').toLowerCase();
      final serviceText = [
        b['description'], b['services'], detailedServices,
      ].whereType<Object>().join(' ').toLowerCase();
      final scheduleText = (b['opening_hours'] ?? '').toString().toLowerCase();
      return (q.isEmpty || searchable.contains(q)) &&
          (location.isEmpty || businessLocation.contains(location)) &&
          (hours.isEmpty || scheduleText.contains(hours)) &&
          (service.isEmpty || serviceText.contains(service));
    }).toList();
  }

  int _businessPlanRank(Map<String, dynamic>? sub) {
    if (sub == null || sub['status'] != 'active') return 0;
    final plan = sub['plan_code']?.toString() ?? '';
    if (plan.endsWith('_premium') || plan.endsWith('_multisucursal')) return 3;
    if (plan.endsWith('_destacado')) return 2;
    return 1;
  }

  String? _businessPlanBadge(Map<String, dynamic> business) {
    final sub = _subscriptionByBusiness[business['id'].toString()];
    if (sub == null || sub['status'] != 'active' || (sub['amount_ars'] as num? ?? 0) <= 0) return null;
    final plan = sub['plan_code']?.toString() ?? '';
    if (plan.endsWith('_premium')) return 'PREMIUM';
    if (plan.endsWith('_multisucursal')) return 'MULTISUCURSAL';
    if (plan.endsWith('_destacado')) return 'DESTACADO';
    return null;
  }

  int _promotionLimit(Map<String, dynamic> business) {
    final sub = _subscriptionByBusiness[business['id'].toString()];
    if (sub == null || sub['status'] != 'active') return 0;
    final plan = sub['plan_code']?.toString() ?? '';
    if (plan.endsWith('_premium') || plan.endsWith('_multisucursal')) return 10;
    if (plan.endsWith('_destacado')) return 5;
    return 0;
  }

  Future<void> _recordBusinessEvent(Map<String, dynamic> business, String event) async {
    try {
      await _db.rpc('record_business_analytics_events', params: {
        'p_business_ids': [business['id']],
        'p_event_type': event,
      });
    } catch (_) {}
  }

  Future<void> _showBusinessAnalytics(Map<String, dynamic> business) async {
    try {
      final rows = await _db.rpc('business_analytics_summary', params: {
        'p_business_id': business['id'],
      }) as List<dynamic>;
      final totals = <String, int>{for (final row in rows) row['event_type'].toString(): (row['total'] as num).toInt()};
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Estadísticas · ${business['name']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            _analyticsLine('Visitas a la ficha', totals['impression'] ?? 0),
            _analyticsLine('Clics en WhatsApp', totals['whatsapp_click'] ?? 0),
            _analyticsLine('Clics en sitio web', totals['website_click'] ?? 0),
            _analyticsLine('Clics en teléfono', totals['phone_click'] ?? 0),
            _analyticsLine('Cómo llegar', totals['directions'] ?? 0),
            const SizedBox(height: 8),
            const Text('Datos de los últimos 30 días.', style: TextStyle(fontSize: 12, color: _businessMuted)),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
        ),
      );
    } catch (e) {
      _message('No se pudieron cargar las estadísticas: $e');
    }
  }

  Widget _analyticsLine(String label, int value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [Expanded(child: Text(label)), Text(value.toString(), style: const TextStyle(fontWeight: FontWeight.bold))]),
  );

  Future<void> _manageBusinessPromotions(Map<String, dynamic> business) async {
    try {
      final rows = await _db.from('business_promotions')
          .select('id,title,description,starts_at,ends_at,status')
          .eq('business_id', business['id'])
          .order('created_at', ascending: false);
      final promotions = List<Map<String, dynamic>>.from(rows);
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Promociones · ${business['name']}'),
          content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tu plan permite hasta ${_promotionLimit(business)} promociones activas.'),
              if (promotions.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Todavía no cargaste promociones.')),
              ...promotions.map((p) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p['title']?.toString() ?? 'Promoción'),
                subtitle: Text('${p['status']} · vence ${p['ends_at']?.toString().split('T').first ?? '—'}'),
                onTap: () => Navigator.pop(ctx, 'edit:${p['id']}'),
                trailing: IconButton(
                  tooltip: 'Eliminar',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => Navigator.pop(ctx, 'delete:${p['id']}'),
                ),
              )),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            FilledButton.icon(onPressed: () => Navigator.pop(ctx, 'new'), icon: const Icon(Icons.add), label: const Text('Nueva promoción')),
          ],
        ),
      );
      if (action == null || !mounted) return;
      if (action == 'new') {
        await _editBusinessPromotion(business);
      } else if (action.startsWith('edit:')) {
        final id = action.substring(5);
        final matches = promotions.where((p) => p['id'].toString() == id).toList();
        if (matches.isNotEmpty) await _editBusinessPromotion(business, matches.first);
      } else if (action.startsWith('delete:')) {
        final id = action.substring(7);
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Eliminar promoción'),
            content: const Text('¿Querés eliminar esta promoción?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
            ],
          ),
        );
        if (confirm == true) {
          await _db.rpc('delete_business_promotion', params: {'p_promotion_id': id});
        }
      }
      await _load();
    } catch (e) {
      _message('No se pudieron administrar las promociones: $e');
    }
  }

  Future<void> _editBusinessPromotion(Map<String, dynamic> business, [Map<String, dynamic>? promotion]) async {
    final title = TextEditingController(text: promotion?['title']?.toString() ?? '');
    final description = TextEditingController(text: promotion?['description']?.toString() ?? '');
    final days = TextEditingController(text: '30');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(promotion == null ? 'Nueva promoción' : 'Editar promoción'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 80, decoration: const InputDecoration(labelText: 'Título')),
          TextField(controller: description, maxLines: 3, maxLength: 300, decoration: const InputDecoration(labelText: 'Descripción')),
          TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Vigencia en días (1 a 90)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok == true) {
      final duration = int.tryParse(days.text) ?? 30;
      if (title.text.trim().length < 3 || duration < 1 || duration > 90) {
        _message('Completá un título y una vigencia entre 1 y 90 días.');
      } else {
        final now = DateTime.now().toUtc();
        await _db.rpc('save_business_promotion', params: {
          'p_business_id': business['id'],
          'p_title': title.text.trim(),
          'p_description': description.text.trim(),
          'p_image_url': promotion?['image_url'],
          'p_starts_at': now.toIso8601String(),
          'p_ends_at': now.add(Duration(days: duration)).toIso8601String(),
          'p_active': true,
          'p_promotion_id': promotion?['id'],
        });
        _message('Promoción guardada.');
      }
    }
    title.dispose();
    description.dispose();
    days.dispose();
  }

  bool _hasMultiBranchPlan(Map<String, dynamic> business) {
    final sub = _subscriptionByBusiness[business['id'].toString()];
    return sub != null && sub['status'] == 'active' &&
        (sub['plan_code']?.toString() ?? '').endsWith('_multisucursal');
  }

  Future<void> _manageBusinessBranches(Map<String, dynamic> business) async {
    try {
      final rows = await _db.from('businesses')
          .select('id,name,address,locality,city,province,status')
          .eq('parent_business_id', business['id'])
          .order('name');
      final branches = List<Map<String, dynamic>>.from(rows);
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Sucursales · ${business['name']}'),
          content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('El plan Multisucursal permite hasta 3 sucursales adicionales. Cada sucursal nueva queda pendiente de aprobación administrativa.'),
              if (branches.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Todavía no registraste sucursales.')),
              ...branches.map((branch) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(branch['name']?.toString() ?? 'Sucursal'),
                subtitle: Text('${branch['locality'] ?? branch['city'] ?? ''} · ${_statusLabel(branch['status'])}'),
              )),
              Text('${branches.length} de 3 sucursales registradas.', style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            FilledButton.icon(
              onPressed: branches.length >= 3 ? null : () => Navigator.pop(ctx, 'new'),
              icon: const Icon(Icons.add_business),
              label: const Text('Agregar sucursal'),
            ),
          ],
        ),
      );
      if (action == 'new' && mounted) await _addBusinessBranch(business);
    } catch (e) {
      _message('No se pudieron cargar las sucursales: $e');
    }
  }

  Future<void> _addBusinessBranch(Map<String, dynamic> business) async {
    final name = TextEditingController();
    final address = TextEditingController();
    final locality = TextEditingController();
    final city = TextEditingController();
    final province = TextEditingController();
    final phone = TextEditingController();
    final whatsapp = TextEditingController();
    final email = TextEditingController();
    final website = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final data = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva sucursal'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _field(name, 'Nombre de la sucursal', required: true),
            _field(address, 'Dirección'),
            _field(locality, 'Localidad'),
            _field(city, 'Ciudad'),
            _field(province, 'Provincia'),
            _field(phone, 'Teléfono', keyboard: TextInputType.phone),
            _field(whatsapp, 'WhatsApp', keyboard: TextInputType.phone),
            _field(email, 'Correo electrónico', keyboard: TextInputType.emailAddress),
            _field(website, 'Sitio web'),
          ]),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
          }, child: const Text('Registrar')),
        ],
      ),
    );
    if (data == true) {
      try {
        await _db.rpc('create_business_branch', params: {
          'p_parent_business_id': business['id'],
          'p_branch_name': name.text.trim(),
          'p_address': _nullIfEmpty(address.text) ,
          'p_locality': _nullIfEmpty(locality.text),
          'p_city': _nullIfEmpty(city.text),
          'p_province': _nullIfEmpty(province.text),
          'p_phone': _nullIfEmpty(phone.text),
          'p_whatsapp': _nullIfEmpty(whatsapp.text),
          'p_email': _nullIfEmpty(email.text),
          'p_website': _nullIfEmpty(website.text),
        });
        _message('Sucursal registrada. Quedó pendiente de aprobación.');
        await _load();
      } catch (e) {
        _message('No se pudo registrar la sucursal: $e');
      }
    }
    for (final c in [name,address,locality,city,province,phone,whatsapp,email,website]) {
      c.dispose();
    }
  }

  Future<void> _changePlan(Map<String, dynamic> business) async {
    final category = business['category']?.toString() ?? '';
    final prefix = category == 'pet_shop' ? 'petshop' : category == 'veterinary' ? 'vet' : 'service';
    final plans = <String, String>{
      '${prefix}_presencia': 'Presencia · Gratis',
      '${prefix}_destacado': 'Destacado · \$ 9.900 por mes',
      '${prefix}_premium': 'Premium · \$ 19.900 por mes',
      if (prefix != 'service') '${prefix}_multisucursal': 'Multisucursal · \$ 34.900 por mes',
    };
    final currentSubscription = _subscriptionByBusiness[business['id'].toString()];
    String selected = currentSubscription?['pending_plan_code']?.toString() ?? currentSubscription?['plan_code']?.toString() ?? plans.keys.first;
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Elegir plan comercial'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Podés cambiar de plan cuando quieras. Los planes pagos se habilitan al acreditarse el pago; Presencia se activa inmediatamente.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: plans.containsKey(selected) ? selected : plans.keys.first,
                items: plans.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) { if (v != null) refresh(() => selected = v); },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, selected), child: const Text('Confirmar plan')),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    try {
      final subscriptionId = await _db.rpc('request_business_plan_change', params: {
        'p_business_id': business['id'],
        'p_plan_code': chosen,
      });
      if (chosen.endsWith('_presencia')) {
        _message('Plan Presencia activado.');
      } else {
        final checkout = await _db.functions.invoke(
          'create-commercial-payment',
          body: {'subscription_id': subscriptionId.toString()},
        );
        final data = checkout.data;
        final paymentUrl = data is Map ? data['init_point']?.toString() : null;
        final uri = paymentUrl == null ? null : Uri.tryParse(paymentUrl);
        if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw Exception('No se pudo abrir el enlace de pago de Mercado Pago.');
        }
        _message('Abrimos Mercado Pago. Cuando el pago se acredite, el plan se activará automáticamente.');
      }
      await _load();
    } catch (e) {
      _message('No se pudo cambiar el plan: $e');
    }
  }

  Future<void> _edit({Map<String, dynamic>? business}) async {
    final editing = business != null;
    bool saving = false;
    final name =
        TextEditingController(text: business?['name']?.toString() ?? '');
    final description =
        TextEditingController(text: business?['description']?.toString() ?? '');
    final email =
        TextEditingController(text: business?['email']?.toString() ?? '');
    final phone =
        TextEditingController(text: business?['phone']?.toString() ?? '');
    final whatsapp =
        TextEditingController(text: business?['whatsapp']?.toString() ?? '');
    final address =
        TextEditingController(text: business?['address']?.toString() ?? '');
    final locality =
        TextEditingController(text: business?['locality']?.toString() ?? '');
    final city =
        TextEditingController(text: business?['city']?.toString() ?? '');
    final instagram =
        TextEditingController(text: business?['instagram']?.toString() ?? '');
    final website =
        TextEditingController(text: business?['website']?.toString() ?? '');
    final hours = TextEditingController(
        text: business?['opening_hours']?.toString() ?? '');
    final matricula = TextEditingController(
        text: business?['matricula']?.toString() ?? '');
    final matriculaConsejo = TextEditingController(
        text: business?['matricula_consejo']?.toString() ?? '');
    final matriculaProvincia = TextEditingController(
        text: business?['matricula_provincia']?.toString() ?? '');
    final existingServices = business == null
        ? <Map<String, dynamic>>[]
        : (_servicesByBusiness[business['id'].toString()] ?? []);
    final services = TextEditingController(
      text: existingServices.isNotEmpty
          ? existingServices.map((item) => item['title'].toString()).join('\n')
          : business?['services']?.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    String? province = business?['province']?.toString();
    String category = business?['category']?.toString() ??
        widget.category ??
        (_categories.first);
    final availableCategories =
        widget.category != null ? [widget.category!] : _categories;

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: Text(editing
                ? 'Editar establecimiento'
                : 'Registrar establecimiento'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (availableCategories.length > 1)
                      DropdownButtonFormField<String>(
                        initialValue: category,
                        decoration: const InputDecoration(
                            labelText: 'Tipo de servicio'),
                        items: availableCategories
                            .map((c) => DropdownMenuItem(
                                value: c, child: Text(_categoryLabel(c))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) refresh(() => category = v);
                        },
                      ),
                    _field(name, 'Nombre del establecimiento', required: true),
                    _field(description, 'Descripción', maxLines: 3),
                    _field(
                        services,
                        category == 'veterinary'
                            ? 'Especialidades y tipos de atención (uno por línea)'
                            : category == 'pet_shop'
                                ? 'Productos y servicios disponibles (uno por línea)'
                                : 'Tipos de servicios ofrecidos (uno por línea)',
                        maxLines: 4),
                    if (category == 'veterinary') ...[
                      _field(
                        matricula,
                        'Matrícula profesional *',
                        required: true,
                      ),
                      _field(matriculaConsejo, 'Consejo / Colegio veterinario'),
                      _field(matriculaProvincia, 'Provincia de matriculación'),
                    ],
                    _field(email, 'Correo electrónico',
                        keyboard: TextInputType.emailAddress),
                    _field(phone, 'Teléfono', keyboard: TextInputType.phone),
                    _field(whatsapp, 'WhatsApp (con código de país)',
                        keyboard: TextInputType.phone),
                    _field(address, 'Dirección'),
                    _field(locality, 'Localidad'),
                    _field(city, 'Ciudad', required: true),
                    DropdownButtonFormField<String>(
                      initialValue: argentinaProvinces.contains(province)
                          ? province
                          : null,
                      decoration: const InputDecoration(labelText: 'Provincia'),
                      items: argentinaProvinces
                          .map(
                              (p) => DropdownMenuItem(value: p, child: Text(p)))
                          .toList(),
                      onChanged: (v) => refresh(() => province = v),
                      validator: (v) =>
                          v == null ? 'Seleccioná una provincia' : null,
                    ),
                    _field(hours, 'Días y horarios de atención'),
                    _field(instagram, 'Instagram'),
                    _field(website, 'Sitio web'),
                  ]),
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Completá nombre, ciudad y provincia para continuar.')),
                            );
                            return;
                          }
                          final user = _db.auth.currentUser;
                          if (user == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Iniciá sesión para registrar un establecimiento.')));
                            return;
                          }
                          refresh(() => saving = true);
                          final data = <String, dynamic>{
                            'name': name.text.trim(),
                            'category': category,
                            'description': _nullIfEmpty(description.text),
                            'email': _nullIfEmpty(email.text),
                            'phone': _nullIfEmpty(phone.text),
                            'whatsapp': _nullIfEmpty(whatsapp.text),
                            'address': _nullIfEmpty(address.text),
                            'locality': _nullIfEmpty(locality.text),
                            'city': city.text.trim(),
                            'province': province,
                            'instagram': _nullIfEmpty(instagram.text),
                            'website': _nullIfEmpty(website.text),
                            'opening_hours': hours.text.trim(),
                            'services': _nullIfEmpty(services.text),
                            if (category == 'veterinary') ...{
                              'matricula': matricula.text.trim(),
                              'matricula_consejo':
                                  _nullIfEmpty(matriculaConsejo.text),
                              'matricula_provincia':
                                  _nullIfEmpty(matriculaProvincia.text),
                            } else ...{
                              'matricula': null,
                              'matricula_consejo': null,
                              'matricula_provincia': null,
                            },
                          };
                          try {
                            String businessId;
                            if (editing) {
                              await _db
                                  .from('businesses')
                                  .update(data)
                                  .eq('id', business['id'])
                                  .eq('owner_id', user.id);
                              businessId = business['id'].toString();
                            } else {
                              data['owner_id'] = user.id;
                              data['status'] = 'pending';
                              final inserted = await _db
                                  .from('businesses')
                                  .insert(data)
                                  .select('id')
                                  .single();
                              businessId = inserted['id'].toString();
                            }
                            final serviceItems = services.text
                                .split('\n')
                                .map((line) => line.trim())
                                .where((line) => line.isNotEmpty)
                                .map((line) => <String, dynamic>{
                                      'title': line,
                                      'description': null,
                                      'price_from': null,
                                      'active': true,
                                    })
                                .toList();
                            // El registro principal ya quedó guardado. Los servicios
                            // detallados son complementarios y no deben bloquearlo.
                            try {
                              await _saveBusinessServices(
                                  businessId, serviceItems);
                            } catch (serviceError) {
                              debugPrint(
                                  'No se pudieron guardar los servicios complementarios: $serviceError');
                            }
                            if (dialogContext.mounted)
                              Navigator.pop(dialogContext, true);
                          } catch (error) {
                            if (dialogContext.mounted) {
                              refresh(() => saving = false);
                              final detail =
                                  error.toString().replaceAll('\n', ' ');
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                  SnackBar(
                                      content:
                                          Text('No se pudo guardar: $detail')));
                            }
                          }
                        },
                  child:
                      Text(editing ? 'Guardar cambios' : 'Enviar a revisión')),
            ],
          ),
        ),
      );
      if (saved == true) {
        _message(editing
            ? 'Establecimiento actualizado.'
            : 'Registro enviado. Se mostrará públicamente cuando sea aprobado.');
        await _load();
      }
    } finally {
      // Esperar el cierre visual del diálogo antes de liberar los controladores.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      for (final c in [
        name,
        description,
        email,
        phone,
        whatsapp,
        address,
        locality,
        city,
        instagram,
        website,
        hours,
        services
      ]) {
        c.dispose();
      }
    }
  }

  Future<void> _saveBusinessServices(
    String businessId,
    List<Map<String, dynamic>> items,
  ) async {
    try {
      await _db.rpc('save_business_services', params: {
        'p_business_id': businessId,
        'p_services': items,
      });
    } catch (error) {
      final message = error.toString();
      final functionMissing = message.contains('PGRST202') ||
          message.toLowerCase().contains('could not find the function') ||
          message
              .toLowerCase()
              .contains('function public.save_business_services');
      if (!functionMissing) rethrow;

      await _db
          .from('business_services')
          .delete()
          .eq('business_id', businessId);
      if (items.isNotEmpty) {
        await _db.from('business_services').insert(
              items
                  .map((item) => {'business_id': businessId, ...item})
                  .toList(),
            );
      }
    }
  }

  Future<void> _delete(Map<String, dynamic> business) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Eliminar establecimiento'),
              content: Text('¿Querés eliminar ${business['name']}?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Eliminar'))
              ],
            ));
    if (ok != true) return;
    try {
      await _db
          .from('businesses')
          .delete()
          .eq('id', business['id'])
          .eq('owner_id', _db.auth.currentUser!.id);
      _message('Establecimiento eliminado.');
      await _load();
    } catch (error) {
      _message('No se pudo eliminar el establecimiento: $error');
    }
  }

  Future<void> _requestAppointment(Map<String, dynamic> b) async {
    final number = (b['whatsapp'] ?? b['phone'] ?? '')
        .toString()
        .replaceAll(RegExp(r'[^0-9]'), '');
    final pet = TextEditingController();
    final service = TextEditingController(text: 'Consulta general');
    final preferredDate = TextEditingController();
    final notes = TextEditingController();
    try {
      final send = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('Solicitar turno'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: pet,
                      decoration: const InputDecoration(
                          labelText: 'Nombre de tu mascota')),
                  TextField(
                      controller: service,
                      decoration:
                          const InputDecoration(labelText: 'Tipo de atención')),
                  TextField(
                      controller: preferredDate,
                      decoration: const InputDecoration(
                          labelText: 'Fecha preferida (opcional)')),
                  TextField(
                      controller: notes,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Comentarios (opcional)')),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Continuar por WhatsApp'))
                ],
              ));
      if (send != true) return;
      final user = _db.auth.currentUser;
      if (user == null) {
        _message('Iniciá sesión para solicitar un turno.');
        return;
      }
      await _db.from('appointment_requests').insert({
        'business_id': b['id'],
        'requester_id': user.id,
        'pet_name': _nullIfEmpty(pet.text),
        'service': service.text.trim(),
        'preferred_date': _nullIfEmpty(preferredDate.text),
        'notes': _nullIfEmpty(notes.text),
        'status': 'pending',
      });
      final message = [
        'Hola, quisiera solicitar un turno en ${b['name']}.',
        if (pet.text.trim().isNotEmpty) 'Mascota: ${pet.text.trim()}',
        'Atención: ${service.text.trim()}',
        if (preferredDate.text.trim().isNotEmpty)
          'Fecha preferida: ${preferredDate.text.trim()}',
        if (notes.text.trim().isNotEmpty) 'Comentarios: ${notes.text.trim()}',
        'Enviado desde PET CONECTA.',
      ].join('\n');
      if (number.isEmpty) {
        _message(
            'Solicitud registrada. La veterinaria no publicó un WhatsApp para continuar la coordinación.');
      } else {
        final uri = Uri.https('wa.me', '/$number', {'text': message});
        final opened =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        _message(opened
            ? 'Solicitud registrada. Continuá por WhatsApp para coordinar.'
            : 'Solicitud registrada. No se pudo abrir WhatsApp.');
      }
    } catch (error) {
      _message('No se pudo registrar la solicitud: $error');
    } finally {
      pet.dispose();
      service.dispose();
      preferredDate.dispose();
      notes.dispose();
    }
  }

  Future<void> _manageAppointments(Map<String, dynamic> business) async {
    try {
      final result = await _db
          .from('appointment_requests')
          .select('id,pet_name,service,preferred_date,notes,status,created_at')
          .eq('business_id', business['id'])
          .order('created_at', ascending: false);
      final requests = List<Map<String, dynamic>>.from(result);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refresh) => AlertDialog(
            title: const Text('Solicitudes de turnos'),
            content: SizedBox(
              width: 520,
              child: requests.isEmpty
                  ? const Text('Todavía no recibiste solicitudes.')
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: requests.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final request = requests[index];
                        final status =
                            request['status']?.toString() ?? 'pending';
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                request['pet_name']?.toString().isNotEmpty ==
                                        true
                                    ? request['pet_name'].toString()
                                    : 'Mascota sin nombre',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            Text('Atención: ${request['service']}'),
                            if ((request['preferred_date'] ?? '')
                                .toString()
                                .isNotEmpty)
                              Text(
                                  'Fecha preferida: ${request['preferred_date']}'),
                            if ((request['notes'] ?? '').toString().isNotEmpty)
                              Text('Comentarios: ${request['notes']}'),
                            Text('Estado: ${_appointmentStatus(status)}'),
                            if (status == 'pending')
                              Wrap(spacing: 8, children: [
                                TextButton(
                                  onPressed: () async {
                                    if (await _updateAppointmentStatus(
                                        request, 'confirmed')) {
                                      refresh(() =>
                                          request['status'] = 'confirmed');
                                    }
                                  },
                                  child: const Text('Confirmar'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    if (await _updateAppointmentStatus(
                                        request, 'rejected')) {
                                      refresh(
                                          () => request['status'] = 'rejected');
                                    }
                                  },
                                  child: const Text('Rechazar'),
                                ),
                              ])
                            else if (status == 'confirmed')
                              TextButton(
                                onPressed: () async {
                                  if (await _updateAppointmentStatus(
                                      request, 'completed')) {
                                    refresh(
                                        () => request['status'] = 'completed');
                                  }
                                },
                                child: const Text('Marcar como realizado'),
                              ),
                          ],
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cerrar'))
            ],
          ),
        ),
      );
    } catch (error) {
      _message('No se pudieron cargar las solicitudes de turnos: $error');
    }
  }

  Future<bool> _updateAppointmentStatus(
    Map<String, dynamic> request,
    String status,
  ) async {
    try {
      await _db.from('appointment_requests').update({
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', request['id']);
      return true;
    } catch (error) {
      _message('No se pudo actualizar el estado del turno: $error');
      return false;
    }
  }

  String _appointmentStatus(String value) => switch (value) {
        'confirmed' => 'Confirmado',
        'rejected' => 'Rechazado',
        'completed' => 'Realizado',
        'cancelled' => 'Cancelado',
        _ => 'Pendiente',
      };

  Future<void> _openMap(Map<String, dynamic> b) async {
    final place = [
      b['address'],
      b['locality'],
      b['city'],
      b['province'],
      'Argentina'
    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(', ');
    final uri = Uri.https(
        'www.google.com', '/maps/search/', {'api': '1', 'query': place});
    await _recordBusinessEvent(b, 'directions');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      _message('No se pudo abrir el mapa.');
    }
  }

  Future<void> _openBusinessWebsite(Map<String, dynamic> b) async {
    final raw = b['website']?.toString() ?? '';
    final uri = Uri.tryParse(raw.startsWith('http') ? raw : 'https://$raw');
    if (uri == null) return;
    await _recordBusinessEvent(b, 'website_click');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _callBusiness(Map<String, dynamic> b) async {
    final number = (b['phone'] ?? '').toString().trim();
    if (number.isEmpty) return;
    await _recordBusinessEvent(b, 'phone_click');
    await launchUrl(Uri(scheme: 'tel', path: number));
  }

  Future<void> _whatsapp(Map<String, dynamic> b) async {
    final number = (b['whatsapp'] ?? b['phone'] ?? '')
        .toString()
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (number.isEmpty) {
      _message('Este establecimiento no publicó un WhatsApp.');
      return;
    }
    await _recordBusinessEvent(b, 'whatsapp_click');
    final uri = Uri.https('wa.me', '/$number',
        {'text': 'Hola, te contacto desde PET CONECTA por ${b['name']}.'});
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      _message('No se pudo abrir WhatsApp.');
    }
  }

  void _message(String value) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    final userId = _db.auth.currentUser?.id;
    return SafeArea(
        child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
              children: [
                Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [_businessGreen, _businessEmerald]),
                        borderRadius: BorderRadius.circular(22)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.storefront_rounded,
                              color: Color(0xFFC6A66B), size: 34),
                          const SizedBox(height: 12),
                          Text(_title,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 25,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                              'Directorio de establecimientos registrados en PET CONECTA para toda la Argentina.',
                              style: const TextStyle(
                                  color: Colors.white, height: 1.4)),
                        ])),
                const SizedBox(height: 14),
                TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                        labelText: widget.category == 'pet_shop'
                            ? 'Buscar PET SHOP, producto o servicio'
                            : widget.servicesMode
                                ? 'Buscar tipo de servicio o prestador'
                                : 'Buscar veterinaria o especialidad',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Borrar búsqueda',
                                onPressed: () {
                                  _search.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close)),
                        border: const OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(
                    controller: _locationSearch,
                    onChanged: (value) => setState(() => _locationFilter = value),
                    decoration: const InputDecoration(
                        labelText: 'Ubicación: localidad, ciudad o provincia',
                        prefixIcon: Icon(Icons.location_on_outlined),
                        border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(
                    controller: _hoursSearch,
                    onChanged: (value) => setState(() => _hoursFilter = value),
                    decoration: const InputDecoration(
                        labelText: 'Horario de atención (ej.: mañana, tarde, sábado)',
                        prefixIcon: Icon(Icons.schedule),
                        border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(
                    controller: _serviceSearch,
                    onChanged: (value) => setState(() => _serviceFilter = value),
                    decoration: InputDecoration(
                        labelText: widget.category == 'veterinary'
                            ? 'Especialidad o tipo de atención'
                            : widget.category == 'pet_shop'
                                ? 'Producto o servicio buscado'
                                : 'Tipo de servicio buscado',
                        prefixIcon: const Icon(Icons.medical_services_outlined),
                        border: const OutlineInputBorder())),
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                        onPressed: _search.text.isEmpty &&
                                _locationFilter.isEmpty &&
                                _hoursFilter.isEmpty &&
                                _serviceFilter.isEmpty
                            ? null
                            : () {
                                _search.clear();
                                _locationSearch.clear();
                                _hoursSearch.clear();
                                _serviceSearch.clear();
                                setState(() {
                                  _locationFilter = '';
                                  _hoursFilter = '';
                                  _serviceFilter = '';
                                });
                              },
                        icon: const Icon(Icons.filter_alt_off),
                        label: const Text('Limpiar filtros'))),
                const SizedBox(height: 10),
                FilledButton.icon(
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.add_business),
                    label: const Text('Registrar mi establecimiento')),
                const SizedBox(height: 14),
                if (!_loading && _error == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${rows.length} resultado(s) encontrado(s)',
                      style: const TextStyle(
                        color: _businessMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (_loading)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator()))
                else if (_error != null)
                  Column(children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(
                        onPressed: _load, child: const Text('Reintentar'))
                  ])
                else if (rows.isEmpty)
                  Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          color: _businessMint,
                          borderRadius: BorderRadius.circular(16)),
                      child: const Text(
                          'No encontramos resultados con esos filtros. Probá cambiar la ubicación, el horario o el servicio buscado.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _businessGreen)))
                else
                  ...rows.map((b) {
                    final own = b['owner_id'] == userId;
                    final approved = b['status'] == 'approved';
                    final location = [b['locality'], b['city'], b['province']]
                        .where((v) => v != null && v.toString().isNotEmpty)
                        .join(', ');
                    final businessPromotions = _promotionsByBusiness[b['id'].toString()] ?? [];
                    return Card(
                        color: Colors.white,
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: double.infinity,
                                    child: Text(
                                      b['name']?.toString() ?? 'Establecimiento',
                                      softWrap: true,
                                      textAlign: TextAlign.start,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        height: 1.25,
                                        fontWeight: FontWeight.bold,
                                        color: _businessGreen,
                                      ),
                                    ),
                                  ),
                                  if (_businessPlanBadge(b) != null || own)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 2,
                                        children: [
                                          if (_businessPlanBadge(b) != null)
                                            Chip(
                                              visualDensity: VisualDensity.compact,
                                              backgroundColor: _businessMint,
                                              label: Text(
                                                _businessPlanBadge(b)!,
                                                style: const TextStyle(
                                                  color: _businessGreen,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          if (own)
                                            Chip(label: Text(_statusLabel(b['status']))),
                                          if (own && _subscriptionByBusiness[b['id'].toString()] != null)
                                            Chip(label: Text(_planStatusLabel(_subscriptionByBusiness[b['id'].toString()]!))),
                                        ],
                                      ),
                                    ),
                                  if ((b['description'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Text(b['description'].toString()),
                                  if (location.isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 7),
                                        child: Text(location,
                                            style: const TextStyle(
                                                color: _businessMuted))),
                                  if ((_servicesByBusiness[
                                              b['id'].toString()] ??
                                          [])
                                      .isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(
                                        '${b['category'] == 'pet_shop' ? 'Productos' : 'Servicios'}: '
                                        '${(_servicesByBusiness[b['id'].toString()] ?? []).map((item) => item['title']).join(', ')}',
                                      ),
                                    )
                                  else if ((b['services'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Text(
                                            '${b['category'] == 'pet_shop' ? 'Productos' : 'Servicios'}: ${b['services']}')),
                                  if ((b['opening_hours'] ?? '')
                                      .toString()
                                      .isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Text(
                                            'Horarios: ${b['opening_hours']}')),
                                  if (businessPromotions.isNotEmpty)
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(top: 10),
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(color: _businessMint, borderRadius: BorderRadius.circular(12)),
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        const Text('PROMOCIONES', style: TextStyle(fontWeight: FontWeight.bold, color: _businessGreen)),
                                        const SizedBox(height: 5),
                                        ...businessPromotions.map((p) => Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text('• ${p['title'] ?? ''}${(p['description'] ?? '').toString().isEmpty ? '' : ': ${p['description']}'}'),
                                        )),
                                      ]),
                                    ),
                                  const SizedBox(height: 10),
                                  Wrap(spacing: 8, runSpacing: 6, children: [
                                    if (approved &&
                                        b['category'] == 'veterinary')
                                      OutlinedButton.icon(
                                          onPressed: () =>
                                              _requestAppointment(b),
                                          icon: const Icon(
                                              Icons.calendar_month_outlined),
                                          label: const Text('Solicitar turno')),
                                    if (approved &&
                                        own &&
                                        b['category'] == 'veterinary')
                                      OutlinedButton.icon(
                                          onPressed: () =>
                                              _manageAppointments(b),
                                          icon: const Icon(
                                              Icons.event_note_outlined),
                                          label: const Text('Ver solicitudes')),
                                    if (approved)
                                      OutlinedButton.icon(
                                          onPressed: () => _whatsapp(b),
                                          icon: const Icon(Icons.chat),
                                          label: const Text('WhatsApp')),
                                    if (approved && (b['phone'] ?? '').toString().isNotEmpty)
                                      OutlinedButton.icon(
                                          onPressed: () => _callBusiness(b),
                                          icon: const Icon(Icons.phone_outlined),
                                          label: const Text('Llamar')),
                                    if (approved && (b['website'] ?? '').toString().isNotEmpty)
                                      OutlinedButton.icon(
                                          onPressed: () => _openBusinessWebsite(b),
                                          icon: const Icon(Icons.language),
                                          label: const Text('Sitio web')),
                                    if (approved)
                                      OutlinedButton.icon(
                                          onPressed: () => _openMap(b),
                                          icon: const Icon(Icons.map_outlined),
                                          label: const Text('Cómo llegar')),
                                    if (!own)
                                      contentModerationMenu(
                                          context: context,
                                          client: _db,
                                          contentType: 'businesses',
                                          contentId: b['id'].toString(),
                                          contentLabel: 'este establecimiento',
                                          onBlocked: () { _load(); }),
                                    if (own && approved && b['parent_business_id'] == null && _hasMultiBranchPlan(b))
                                      OutlinedButton.icon(
                                          onPressed: () => _manageBusinessBranches(b),
                                          icon: const Icon(Icons.store_mall_directory_outlined),
                                          label: const Text('Sucursales')),
                                    if (own && approved && _promotionLimit(b) > 0)
                                      OutlinedButton.icon(
                                          onPressed: () => _manageBusinessPromotions(b),
                                          icon: const Icon(Icons.local_offer_outlined),
                                          label: const Text('Promociones')),
                                    if (own && approved && _businessPlanRank(_subscriptionByBusiness[b['id'].toString()]) > 1)
                                      OutlinedButton.icon(
                                          onPressed: () => _showBusinessAnalytics(b),
                                          icon: const Icon(Icons.analytics_outlined),
                                          label: const Text('Estadísticas')),
                                    if (own && approved && b['parent_business_id'] == null)
                                      OutlinedButton.icon(
                                          onPressed: () => _changePlan(b),
                                          icon: const Icon(Icons.workspace_premium_outlined),
                                          label: const Text('Cambiar plan')),
                                    if (own)
                                      TextButton.icon(
                                          onPressed: () => _edit(business: b),
                                          icon: const Icon(Icons.edit_outlined),
                                          label: const Text('Editar datos')),
                                    if (own && !approved)
                                      TextButton.icon(
                                          onPressed: () => _delete(b),
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          label: const Text('Eliminar')),
                                  ]),
                                ])));
                  }),
              ],
            )));
  }

  Widget _field(TextEditingController controller, String label,
          {bool required = false, int maxLines = 1, TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboard,
            decoration: InputDecoration(
                labelText: label, border: const OutlineInputBorder()),
            validator: required
                ? (v) =>
                    v == null || v.trim().isEmpty ? 'Completá este dato' : null
                : null),
      );

  String? _nullIfEmpty(String value) =>
      value.trim().isEmpty ? null : value.trim();
  String _planStatusLabel(Map<String, dynamic> sub) {
    final status = sub['status']?.toString() ?? 'pending_payment';
    final plan = sub['plan_code']?.toString() ?? 'Plan';
    final due = sub['due_on']?.toString();
    final label = switch (status) {
      'active' => 'Activo',
      'honorary' => 'Honorífico',
      'blocked' => 'Bloqueado por falta de pago',
      'pending_payment' => 'Pendiente de pago',
      _ => status,
    };
    final pending = sub['pending_plan_code']?.toString();
    return '${plan.replaceAll('_', ' ')} · $label${pending == null ? '' : ' · cambio solicitado: ${pending.replaceAll('_', ' ')}'}${due == null ? '' : ' · vence $due'}';
  }

  String _statusLabel(dynamic status) => switch (status?.toString()) {
        'approved' => 'Aprobado',
        'rejected' => 'Requiere cambios',
        'suspended' => 'Suspendido',
        _ => 'Pendiente'
      };
  String _categoryLabel(String c) => switch (c) {
        'grooming' => 'Peluquería',
        'walker' => 'Paseador',
        'boarding' => 'Guardería',
        'trainer' => 'Adiestramiento',
        'transport' => 'Traslados',
        'shelter' => 'Refugio',
        'other' => 'Otro servicio',
        'pet_shop' => 'Pet shop',
        _ => 'Veterinaria'
      };
}
