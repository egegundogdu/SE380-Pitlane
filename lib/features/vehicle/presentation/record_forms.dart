import '../../../l10n/garaj_strings.dart';

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../core/application/failures.dart';
import '../../../core/application/garage_controller.dart';
import '../../../core/domain/domain.dart';
import '../../../core/theme/garaj_theme.dart';
import '../../../core/widgets/garaj_widgets.dart';

const _uuid = Uuid();
final fuelLabels = {
  'benzin': GarajStrings.tr.uiBenzin,
  'dizel': GarajStrings.tr.uiDizel,
  'lpg': GarajStrings.tr.uiLpg,
  'electric': GarajStrings.tr.uiElektrik,
};

/// Fuel entries are litre based; an electric vehicle profile has no entry type.
final fuelEntryLabels = {
  for (final type in DomainRules.fuelEntryTypes) type: fuelLabels[type]!,
};

String _initialFuelType(Vehicle? vehicle) =>
    vehicle?.fuelTypes
        .map(DomainRules.canonicalFuelType)
        .firstWhere(
          DomainRules.fuelEntryTypes.contains,
          orElse: () => 'benzin',
        ) ??
    'benzin';
final categoryLabels = {
  'fuel': GarajStrings.tr.uiYakit,
  'service': GarajStrings.tr.uiBakim,
  'insurance': GarajStrings.tr.uiSigortaKasko,
  'tax_fees': GarajStrings.tr.uiVergiMuayene,
  'parking_toll': GarajStrings.tr.uiOtoparkOtoyol,
  'wash': GarajStrings.tr.uiYikama,
  'fines': GarajStrings.tr.uiCeza,
  'other': GarajStrings.tr.uiDiger,
};
final serviceLabels = {
  'periodic': GarajStrings.tr.uiPeriyodikBakim,
  'oil': GarajStrings.tr.uiYagVeFiltre,
  'inspection': GarajStrings.tr.uiMuayene,
  'repair': GarajStrings.tr.uiOnarim,
  'tires': GarajStrings.tr.uiLastik,
  'battery': GarajStrings.tr.uiAku,
  'brakes': GarajStrings.tr.uiFren,
  'other': GarajStrings.tr.uiDiger,
};

Future<void> showVehicleForm(BuildContext context, {Vehicle? vehicle}) =>
    _open(context, _VehicleForm(vehicle: vehicle));
Future<void> showFuelForm(BuildContext context, {FuelEntry? entry}) =>
    _open(context, _FuelForm(entry: entry));
Future<void> showServiceForm(BuildContext context, {ServiceRecord? record}) =>
    _open(context, _ServiceForm(record: record));
Future<void> showExpenseForm(BuildContext context, {Expense? expense}) =>
    _open(context, _ExpenseForm(expense: expense));
Future<void> showKmForm(BuildContext context) =>
    _open(context, const _KmForm());
Future<void> showIssueForm(BuildContext context) =>
    _open(context, const _IssueForm());

/// Forms are a task of their own: they cover the tab bar instead of sitting
/// above it, so the save bar is the only bar at the bottom.
Future<void> _open(BuildContext context, Widget child) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => child));

class _FormPage extends StatelessWidget {
  const _FormPage({
    required this.title,
    required this.children,
    required this.onSave,
    required this.busy,
    this.onDelete,
    this.error,
    this.queuedShown = false,
  });
  final String title;
  final List<Widget> children;
  final Future<void> Function() onSave;
  final Future<void> Function()? onDelete;
  final bool busy;
  final String? error;

  /// The form opened on a change still waiting to be sent, which the
  /// record lists do not show yet; say so, or the values look wrong.
  final bool queuedShown;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (onDelete != null)
            IconButton(
              tooltip: GarajStrings.tr.uiKaydiSil,
              onPressed: busy ? null : onDelete,
              icon: Icon(Icons.delete_outline_rounded, color: p.danger),
            ),
        ],
      ),
      // The save bar lives in the body, so it rides above the keyboard and
      // is always one tap away however long the form is.
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      if (queuedShown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: InfoNote(
                            GarajStrings.tr.uiBekleyenDegisiklikGosteriliyor,
                            icon: Icons.schedule_rounded,
                          ),
                        ),
                      ...children,
                      const SizedBox(height: 16),
                      Text(
                        GarajStrings.tr.uiBaglantiYoksaKayitGuvenleBekletilirVe,
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Why a save failed stands next to the button that
                        // failed, not at the end of a long list.
                        if (error != null)
                          Semantics(
                            liveRegion: true,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InfoNote(
                                error!,
                                icon: Icons.error_outline_rounded,
                                tone: Tone.danger,
                              ),
                            ),
                          ),
                        FilledButton.icon(
                          onPressed: busy ? null : onSave,
                          icon: busy
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(
                            busy
                                ? GarajStrings.tr.uiKaydediliyor
                                : GarajStrings.tr.save,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

mixin _FormActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;

  /// Set when an edit form opened on a queued, not yet sent, change.
  bool queuedShown = false;
  bool _draftReady = false, _saved = false;
  String? error;
  final formKey = GlobalKey<FormState>();
  String? get draftKey => null;
  Map<String, TextEditingController> get draftFields => const {};
  Map<String, dynamic> get draftExtra => const {};
  void restoreExtra(Map<String, dynamic> data) {}

  /// The account the form was opened in; it saves only into that account.
  late final String _owner;
  @override
  void initState() {
    super.initState();
    _owner = ref.read(garageProvider).userId;
    Future.microtask(() {
      if (!mounted) return;
      final key = draftKey;
      if (key == null) return;
      final saved = ref.read(garageProvider.notifier).readDraft(key);
      if (saved != null) {
        for (final entry in draftFields.entries) {
          if (saved[entry.key] is String) {
            entry.value.text = saved[entry.key] as String;
          }
        }
        restoreExtra(saved);
      }
      for (final controller in draftFields.values) {
        controller.addListener(persistDraft);
      }
      _draftReady = true;
      setState(() {});
    });
  }

  void persistDraft() {
    if (!_draftReady || _saved || busy || draftKey == null) return;
    ref.read(garageProvider.notifier).saveDraft(draftKey!, {
      for (final e in draftFields.entries) e.key: e.value.text,
      ...draftExtra,
    });
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    persistDraft();
  }

  @override
  void dispose() {
    _draftReady = false;
    super.dispose();
  }

  Future<void> submit(
    Future<void> Function() action, {
    bool validate = true,
  }) async {
    if (ref.read(garageProvider).userId != _owner) {
      setState(() => error = GarajStrings.tr.uiHesapDegistiFormuYenidenAc);
      return;
    }
    if (validate && !(formKey.currentState?.validate() ?? true)) {
      // Field messages may sit above the visible part of a long form.
      setState(() => error = GarajStrings.tr.uiIsaretliAlanlariKontrolEt);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      _saved = true;
      if (draftKey != null) {
        await ref.read(garageProvider.notifier).clearDraft(draftKey!);
      }
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
      if (mounted) Navigator.pop(context);
    } on _StayOnForm {
      // The user chose to review the form instead of confirming a duplicate.
    } catch (e) {
      if (mounted) {
        setState(() => error = userMessage(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> delete(String source, String id) async {
    if (await confirmDelete(context) && mounted) {
      await submit(
        () => ref.read(garageProvider.notifier).deleteRecord(source, id),
        validate: false,
      );
    }
  }

  /// [min] and [max] bound a [_Numeric.whole] value; [maxLength] mirrors the
  /// database limit so the server never refuses a value the form accepted.
  Widget field(
    String label,
    TextEditingController controller, {
    bool required = false,
    _Numeric? number,
    int? min,
    int? max,
    int? maxLength,
    int lines = 1,
    String? suffix,
    String? hint,
    ValueChanged<String>? onChanged,
  }) => Padding(
    key: ObjectKey(controller),
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        hintText: hint,
      ),
      keyboardType: number?.keyboard ?? TextInputType.text,
      inputFormatters: [
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      maxLines: lines,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return GarajStrings.tr.uiBuAlaniDoldurun;
        // The length formatter only stops typing; a value restored from a
        // draft is checked here.
        if (maxLength != null && text.length > maxLength) {
          return GarajStrings.tr.uiEnFazlaKarakter('$maxLength');
        }
        if (number == null || text.isEmpty) return null;
        final parsed = number.parse(text);
        if (parsed == null) {
          return number == _Numeric.whole
              ? GarajStrings.tr.uiGecerliBirTamSayiGirin
              : GarajStrings.tr.uiGecerliBirSayiGirin;
        }
        if ((min != null && parsed < min) || (max != null && parsed > max)) {
          return GarajStrings.tr.uiDegerAraligi(
            _grouped(min ?? 0),
            _grouped(max ?? parsed.round()),
          );
        }
        return null;
      },
    ),
  );

  /// Looks and reads like the text fields around it; a tap opens the picker.
  Widget dateField(
    String label,
    DateTime? value,
    ValueChanged<DateTime> onChange, {
    bool future = false,
    String? placeholder,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () =>
          pickDate(context, value ?? clock.now(), onChange, future: future),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
        ),
        child: Text(
          value == null ? (placeholder ?? '') : dateText(value),
          style: context.text.bodyLarge?.copyWith(
            color: value == null ? context.palette.inkMuted : null,
          ),
        ),
      ),
    ),
  );

  /// Two short fields side by side when they fit, stacked when they do not.
  Widget pair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth >= 340 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.3
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          )
        : Column(children: [first, second]),
  );
  Widget select(
    String label,
    String value,
    Map<String, String> options,
    ValueChanged<String> onChange,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: options.entries
          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
          .toList(),
      onChanged: (v) {
        if (v != null) onChange(v);
      },
    ),
  );
}

class _StayOnForm implements Exception {}

/// How a numeric field reads its text. Validation and saving share the
/// parser, so a value that passes validation is the value that is stored.
enum _Numeric {
  /// Kilometres, years and intervals; a dot only groups thousands.
  whole(TextInputType.number),
  money(TextInputType.numberWithOptions(decimal: true)),
  liters(TextInputType.numberWithOptions(decimal: true));

  const _Numeric(this.keyboard);
  final TextInputType keyboard;

  int? parse(String text) => switch (this) {
    whole => parseTurkishInteger(text),
    money => parseTurkishMoney(text),
    liters => parseTurkishLiters(text),
  };
}

/// Years read better ungrouped; kilometre bounds need the thousands dots.
String _grouped(int value) => value < 10000
    ? '$value'
    : NumberFormat.decimalPattern('tr_TR').format(value);

int _int(TextEditingController c) => parseTurkishInteger(c.text) ?? 0;
int _money(TextEditingController c) => parseTurkishMoney(c.text) ?? 0;
int _liters(TextEditingController c) => parseTurkishLiters(c.text) ?? 0;

String _decimal(int value, int divider) => value == 0
    ? ''
    : (value / divider)
          .toStringAsFixed(divider == 1000 ? 3 : 2)
          .replaceAll('.', ',');
Future<void> pickDate(
  BuildContext context,
  DateTime current,
  ValueChanged<DateTime> onChange, {
  bool future = false,
}) async {
  final now = clock.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: current,
    firstDate: DateTime(1980),
    lastDate: future
        ? DateTime(now.year + 30)
        : DateTime(now.year, now.month, now.day),
  );
  if (picked != null) onChange(picked);
}

class _VehicleForm extends ConsumerStatefulWidget {
  const _VehicleForm({this.vehicle});
  final Vehicle? vehicle;
  @override
  ConsumerState<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<_VehicleForm>
    with _FormActions<_VehicleForm> {
  /// The version the form opened on; the save is what differs from it.
  Vehicle? _opened;
  @override
  String get draftKey => 'vehicle:${widget.vehicle?.id ?? 'new'}';
  @override
  Map<String, TextEditingController> get draftFields => {
    'brand': brand,
    'model': model,
    'year': year,
    'plate': plate,
    'engine': engine,
    'color': color,
    'km': km,
    'intervalKm': intervalKm,
    'intervalMonths': intervalMonths,
    'lastKm': lastKm,
  };
  @override
  Map<String, dynamic> get draftExtra => {
    'fuelTypes': fuelTypes,
    'knowsService': knowsService,
    'lastService': lastService.toIso8601String(),
    for (final e in nullableDates.entries) e.key: e.value?.toIso8601String(),
  };
  @override
  void restoreExtra(Map<String, dynamic> d) {
    if (d['fuelTypes'] is List) {
      fuelTypes = List<String>.from(d['fuelTypes'] as List);
    }
    knowsService = d['knowsService'] == true;
    lastService =
        DateTime.tryParse(d['lastService'] as String? ?? '') ?? lastService;
    for (final key in nullableDates.keys) {
      nullableDates[key] = DateTime.tryParse(d[key] as String? ?? '');
    }
  }

  final brand = TextEditingController(),
      model = TextEditingController(),
      year = TextEditingController(),
      plate = TextEditingController(),
      engine = TextEditingController(),
      color = TextEditingController(),
      km = TextEditingController(),
      intervalKm = TextEditingController(text: '15000'),
      intervalMonths = TextEditingController(text: '12'),
      lastKm = TextEditingController();
  List<String> fuelTypes = ['benzin'];
  bool knowsService = false;
  DateTime lastService = clock.now();
  final nullableDates = <String, DateTime?>{
    'inspection': null,
    'traffic': null,
    'casco': null,
  };
  @override
  void initState() {
    super.initState();
    final v = widget.vehicle == null
        ? null
        : ref.read(garageProvider.notifier).latest(widget.vehicle!);
    queuedShown = !identical(v, widget.vehicle);
    _opened = v;
    if (v != null) {
      brand.text = v.brand;
      model.text = v.model;
      year.text = '${v.year}';
      plate.text = v.plate;
      engine.text = v.engine;
      color.text = v.color;
      intervalKm.text = '${v.serviceIntervalKm}';
      intervalMonths.text = '${v.serviceIntervalMonths}';
      fuelTypes = [...v.fuelTypes];
      nullableDates['inspection'] = v.inspectionDue;
      nullableDates['traffic'] = v.trafficInsuranceDue;
      nullableDates['casco'] = v.cascoDue;
    } else {
      year.text = '${clock.now().year}';
      final d = ref.read(garageProvider.notifier).readDraft('vehicle');
      if (d != null) {
        brand.text = d['brand'] as String? ?? '';
        model.text = d['model'] as String? ?? '';
        plate.text = d['plate'] as String? ?? '';
        km.text = d['km'] as String? ?? '';
      }
    }
  }

  void draft(String _) => persistDraft();
  @override
  void dispose() {
    for (final c in [
      brand,
      model,
      year,
      plate,
      engine,
      color,
      km,
      intervalKm,
      intervalMonths,
      lastKm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    queuedShown: queuedShown,
    title: widget.vehicle == null
        ? GarajStrings.tr.uiGarajinaAracEkle
        : GarajStrings.tr.uiAracBilgileri,
    busy: busy,
    error: error,
    onDelete: widget.vehicle == null
        ? null
        : () => delete('vehicle', widget.vehicle!.id),
    onSave: () => submit(() async {
      // Fields without a control here keep the version the form opened on.
      final old = _opened;
      final v = Vehicle(
        id: old?.id ?? _uuid.v4(),
        userId: ref.read(garageProvider).userId,
        brand: brand.text.trim(),
        model: model.text.trim(),
        year: _int(year),
        plate: plate.text.trim().toUpperCase(),
        engine: engine.text.trim(),
        color: color.text.trim(),
        fuelTypes: fuelTypes,
        serviceIntervalKm: _int(intervalKm),
        serviceIntervalMonths: _int(intervalMonths),
        inspectionDue: nullableDates['inspection'],
        trafficInsuranceDue: nullableDates['traffic'],
        cascoDue: nullableDates['casco'],
        fuelLevelPct: old?.fuelLevelPct,
        fuelLevelAt: old?.fuelLevelAt,
        engineStatus: old?.engineStatus ?? 'unknown',
        engineStatusAt: old?.engineStatusAt,
        engineStatusNote: old?.engineStatusNote ?? '',
        photoPath: old?.photoPath,
        remindersEnabled: old?.remindersEnabled ?? false,
        remindKmBefore: old?.remindKmBefore ?? 1000,
        remindDaysBefore: old?.remindDaysBefore ?? 14,
        version: old?.version ?? 1,
      );
      await ref
          .read(garageProvider.notifier)
          .saveVehicle(
            v,
            initialKm: old == null ? _int(km) : null,
            lastServiceDate: old == null && knowsService ? lastService : null,
            lastServiceKm: old == null && knowsService && lastKm.text.isNotEmpty
                ? _int(lastKm)
                : null,
            shown: old,
          );
      await ref.read(garageProvider.notifier).clearDraft('vehicle');
    }),
    children: [
      Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              GarajStrings.tr.uiBilgilerinDahaSonraHerZamanDuzenlenebilir,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.inkMuted,
              ),
            ),
            SectionHeading(GarajStrings.tr.uiAracBilgileri),
            pair(
              field(
                GarajStrings.tr.uiMarka,
                brand,
                required: true,
                maxLength: DomainRules.maxBrandLength,
                onChanged: draft,
              ),
              field(
                GarajStrings.tr.uiModel,
                model,
                required: true,
                maxLength: DomainRules.maxModelLength,
                onChanged: draft,
              ),
            ),
            pair(
              field(
                GarajStrings.tr.uiPlaka,
                plate,
                required: true,
                maxLength: DomainRules.maxPlateLength,
                onChanged: draft,
              ),
              field(
                GarajStrings.tr.uiModelYili,
                year,
                required: true,
                number: _Numeric.whole,
                min: DomainRules.minModelYear,
                max: clock.now().year + 1,
              ),
            ),
            field(
              GarajStrings.tr.uiRenk,
              color,
              maxLength: DomainRules.maxLabelLength,
            ),
            SectionHeading(GarajStrings.tr.uiMotorVeKilometre),
            field(
              GarajStrings.tr.uiMotorBilgisi,
              engine,
              maxLength: DomainRules.maxLabelLength,
              hint: GarajStrings.tr.uiOrn16Tdi,
            ),
            if (widget.vehicle == null)
              field(
                GarajStrings.tr.uiGuncelKilometre,
                km,
                required: true,
                number: _Numeric.whole,
                min: 0,
                max: DomainRules.maxOdometerKm,
                suffix: 'km',
                onChanged: draft,
              ),
            Text(GarajStrings.tr.uiYakitTuru, style: context.text.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: fuelLabels.entries
                  .map(
                    (e) => FilterChip(
                      label: Text(e.value),
                      selected: fuelTypes.contains(e.key),
                      onSelected: (yes) => setState(() {
                        if (yes) {
                          fuelTypes.add(e.key);
                        } else if (fuelTypes.length > 1) {
                          fuelTypes.remove(e.key);
                        }
                      }),
                    ),
                  )
                  .toList(),
            ),
            SectionHeading(GarajStrings.tr.uiBakimPlani2),
            pair(
              field(
                GarajStrings.tr.uiBakimAraligi,
                intervalKm,
                number: _Numeric.whole,
                min: 1,
                max: DomainRules.maxServiceIntervalKm,
                required: true,
                suffix: 'km',
              ),
              field(
                GarajStrings.tr.uiZamanAraligi,
                intervalMonths,
                number: _Numeric.whole,
                min: DomainRules.minServiceIntervalMonths,
                max: DomainRules.maxServiceIntervalMonths,
                required: true,
                suffix: 'ay',
              ),
            ),
            if (widget.vehicle == null) ...[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(GarajStrings.tr.uiSonBakimBilgileriniBiliyorum),
                subtitle: Text(GarajStrings.tr.uiBilmiyorsanBosBirakabilirsin),
                value: knowsService,
                onChanged: (v) => setState(() => knowsService = v),
              ),
              if (knowsService) ...[
                const SizedBox(height: 8),
                pair(
                  dateField(
                    GarajStrings.tr.uiSonBakim2,
                    lastService,
                    (d) => setState(() => lastService = d),
                  ),
                  field(
                    GarajStrings.tr.uiSonBakimKilometresi,
                    lastKm,
                    number: _Numeric.whole,
                    min: 0,
                    max: DomainRules.maxOdometerKm,
                    suffix: 'km',
                  ),
                ),
              ],
            ],
            SectionHeading(GarajStrings.tr.uiBelgeTarihleri),
            for (final e in {
              'inspection': GarajStrings.tr.uiMuayene,
              'traffic': GarajStrings.tr.uiTrafikSigortasi,
              'casco': GarajStrings.tr.uiKasko,
            }.entries)
              dateField(
                e.value,
                nullableDates[e.key],
                (d) => setState(() => nullableDates[e.key] = d),
                future: true,
                placeholder: GarajStrings.tr.uiTarihEkle,
              ),
          ],
        ),
      ),
    ],
  );
}

class _FuelForm extends ConsumerStatefulWidget {
  const _FuelForm({this.entry});
  final FuelEntry? entry;
  @override
  ConsumerState<_FuelForm> createState() => _FuelFormState();
}

class _FuelFormState extends ConsumerState<_FuelForm>
    with _FormActions<_FuelForm> {
  /// The version the form opened on; the save is what differs from it.
  FuelEntry? _opened;
  @override
  String get draftKey =>
      'fuel:${widget.entry?.vehicleId ?? ref.read(garageProvider).activeVehicle?.id}:${widget.entry?.id ?? 'new'}';
  @override
  Map<String, TextEditingController> get draftFields => {
    'amount': amount,
    'liters': liters,
    'price': price,
    'station': station,
    'km': km,
    'notes': notes,
  };
  @override
  Map<String, dynamic> get draftExtra => {
    'fuelType': fuelType,
    'date': date.toIso8601String(),
    'full': full,
    'stationId': stationId,
    'vehicleId': targetVehicleId,
  };
  @override
  void restoreExtra(Map<String, dynamic> d) {
    fuelType = DomainRules.canonicalFuelType(
      d['fuelType'] as String? ?? fuelType,
    );
    date = DateTime.tryParse(d['date'] as String? ?? '') ?? date;
    full = d['full'] == true;
    stationId = d['stationId'] as String?;
    targetVehicleId = d['vehicleId'] as String? ?? targetVehicleId;
  }

  final amount = TextEditingController(),
      liters = TextEditingController(),
      price = TextEditingController(),
      station = TextEditingController(),
      km = TextEditingController(),
      notes = TextEditingController();
  String fuelType = 'benzin';
  DateTime date = clock.now();
  bool full = false;
  String? stationId;

  /// An edited entry stays on its own vehicle. Null means the selected
  /// vehicle; the app-wide selection never changes.
  String? targetVehicleId;
  Vehicle? _vehicle(GarageState state) =>
      state.vehicles.where((v) => v.id == targetVehicleId).firstOrNull ??
      state.activeVehicle;
  @override
  void initState() {
    super.initState();
    final e = widget.entry == null
        ? null
        : ref.read(garageProvider.notifier).latest(widget.entry!);
    queuedShown = !identical(e, widget.entry);
    _opened = e;
    targetVehicleId = e?.vehicleId;
    final vehicle = ref.read(garageProvider).activeVehicle;
    fuelType = _initialFuelType(vehicle);
    if (e != null) {
      amount.text = _decimal(e.amountKurus, 100);
      liters.text = _decimal(e.litersMilli, 1000);
      price.text = _decimal(e.unitPriceKurus, 100);
      station.text = e.stationName;
      stationId = e.stationId;
      date = e.filledAt;
      fuelType = DomainRules.canonicalFuelType(e.fuelType);
      full = e.isFullTank;
      km.text = e.odometerKm?.toString() ?? '';
      notes.text = e.notes;
    } else {
      final d = ref.read(garageProvider.notifier).readDraft('fuel');
      if (d != null) {
        amount.text = '${d['amount'] ?? ''}';
        liters.text = '${d['liters'] ?? ''}';
        price.text = '${d['price'] ?? ''}';
        station.text = '${d['station'] ?? ''}';
        km.text = '${d['km'] ?? ''}';
        notes.text = '${d['notes'] ?? ''}';
        fuelType = DomainRules.canonicalFuelType(
          d['fuelType'] as String? ?? fuelType,
        );
        if (d['date'] is String) {
          date = DateTime.tryParse(d['date'] as String) ?? date;
        }
      }
    }
  }

  void draft([String _ = '']) {
    persistDraft();
  }

  @override
  void dispose() {
    for (final c in [amount, liters, price, station, km, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(garageProvider);
    final typed = station.text.trim();
    final sameName = stationId == null
        ? DomainRules.stationsNamed(state.stations, typed)
        : const <Station>[];
    // The vehicle's recent stations while nothing is typed (or one of them
    // is chosen); the branches sharing a typed name when one must be picked.
    final suggestions = <(Station, String?)>[
      if (typed.isEmpty || stationId != null)
        for (final recent in DomainRules.recentStations(
          fuel: state.fuelEntries,
          stations: state.stations,
          vehicleId: _vehicle(state)?.id ?? '',
        ))
          (
            recent.station,
            GarajStrings.tr.uiSonYakitAlimi(dateText(recent.lastVisit)),
          )
      else if (sameName.length > 1)
        for (final match in sameName)
          (match, match.address.isEmpty ? null : match.address),
    ];
    final consistent =
        (_money(amount) - ((_liters(liters) * _money(price) + 500) ~/ 1000))
            .abs() <
        50;
    return _FormPage(
      queuedShown: queuedShown,
      title: widget.entry == null
          ? GarajStrings.tr.uiYakitKaydi
          : GarajStrings.tr.uiYakitKaydiniDuzenle,
      busy: busy,
      error: error,
      onDelete: widget.entry == null
          ? null
          : () => delete('fuel', widget.entry!.id),
      onSave: () => submit(() async {
        if (_money(amount) <= 0 || _liters(liters) <= 0) {
          throw Exception(GarajStrings.tr.uiTutarVeLitreSifirdanBuyukOlmali);
        }
        final v = _vehicle(state);
        if (v == null) throw Exception(GarajStrings.tr.uiOnceBirAracEkleyin);
        final existing = widget.entry;
        if (state.fuelEntries.any(
          (e) =>
              e.vehicleId == v.id &&
              e.id != existing?.id &&
              e.filledAt.year == date.year &&
              e.filledAt.month == date.month &&
              e.filledAt.day == date.day &&
              (e.amountKurus - _money(amount)).abs() <= 50 &&
              (e.litersMilli - _liters(liters)).abs() <= 100,
        )) {
          final yes = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(GarajStrings.tr.uiOlasiTekrarKayit),
              content: Text(GarajStrings.tr.uiAyniGunBenzerTutarVeLitreyle),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text(GarajStrings.tr.uiKontrolEt),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(GarajStrings.tr.uiYineDeKaydet),
                ),
              ],
            ),
          );
          if (yes != true) throw _StayOnForm();
        }
        // A typed name that one station already has is that station, so a
        // second visit never opens a duplicate. When branches share the
        // name, the user picks one from the list or names the branch.
        Station? newStation, named;
        final name = station.text.trim();
        if (name.isNotEmpty && stationId == null) {
          final matches = DomainRules.stationsNamed(state.stations, name);
          if (matches.length > 1) {
            throw Exception(GarajStrings.tr.uiAyniAdliBirdenFazlaIstasyon);
          }
          named = matches.firstOrNull;
          if (named == null) newStation = Station(id: _uuid.v4(), name: name);
        }
        final e = FuelEntry(
          id: existing?.id ?? _uuid.v4(),
          vehicleId: v.id,
          filledAt: date,
          fuelType: fuelType,
          litersMilli: _liters(liters),
          unitPriceKurus: _money(price) > 0
              ? _money(price)
              : (_money(amount) * 1000 + _liters(liters) ~/ 2) ~/
                    _liters(liters),
          amountKurus: _money(amount),
          stationId: stationId ?? named?.id ?? newStation?.id,
          stationName: named?.name ?? name,
          odometerKm: km.text.isEmpty ? null : _int(km),
          isFullTank: full,
          notes: notes.text.trim(),
          version: existing?.version ?? 1,
        );
        await ref
            .read(garageProvider.notifier)
            .saveFuel(e, station: newStation, shown: _opened);
        await ref.read(garageProvider.notifier).clearDraft('fuel');
      }),
      children: [
        Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              select(
                GarajStrings.tr.uiYakitTuru,
                fuelType,
                {
                  ...fuelEntryLabels,
                  // Keep an unexpected stored code selectable instead of
                  // failing the dropdown; saving it again is then explicit.
                  if (!fuelEntryLabels.containsKey(fuelType))
                    fuelType: GarajStrings.tr.uiDiger,
                },
                (v) => setState(() {
                  fuelType = v;
                  draft();
                }),
              ),
              dateField(
                GarajStrings.tr.uiYakitTarihi,
                date,
                (d) => setState(() {
                  date = pickedDayMoment(d, current: date);
                  draft();
                }),
              ),
              field(
                GarajStrings.tr.uiYakitTutari,
                amount,
                number: _Numeric.money,
                required: true,
                suffix: '₺',
                onChanged: (v) {
                  draft(v);
                  setState(() {});
                },
              ),
              pair(
                field(
                  GarajStrings.tr.uiMiktar,
                  liters,
                  number: _Numeric.liters,
                  required: true,
                  suffix: 'L',
                  onChanged: (v) {
                    draft(v);
                    setState(() {});
                  },
                ),
                field(
                  GarajStrings.tr.uiLitreFiyati,
                  price,
                  number: _Numeric.money,
                  suffix: GarajStrings.tr.uiL4,
                  onChanged: (v) {
                    draft(v);
                    setState(() {});
                  },
                ),
              ),
              if (amount.text.isNotEmpty &&
                  liters.text.isNotEmpty &&
                  price.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: StatusPill(
                    consistent
                        ? GarajStrings.tr.uiTutarLitreVeFiyatTutarli
                        : GarajStrings.tr.uiTutarLitreVeFiyatiKontrolEt,
                    icon: consistent
                        ? Icons.check_circle_outline
                        : Icons.info_outline,
                    tone: consistent ? Tone.ok : Tone.warn,
                  ),
                ),
              field(
                GarajStrings.tr.uiIstasyonSube,
                station,
                maxLength: DomainRules.maxTitleLength,
                hint: GarajStrings.tr.uiIstasyonOrnegi,
                onChanged: (v) {
                  setState(() => stationId = null);
                  draft(v);
                },
              ),
              if (suggestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (suggested, detail) in suggestions)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: Icon(
                            suggested.id == stationId
                                ? Icons.check_circle
                                : Icons.local_gas_station_outlined,
                            color: suggested.id == stationId
                                ? context.palette.accent
                                : context.palette.inkMuted,
                          ),
                          title: Text(suggested.name),
                          subtitle: detail == null ? null : Text(detail),
                          onTap: () => setState(() {
                            station.text = suggested.name;
                            stationId = suggested.id;
                            draft();
                          }),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              field(
                GarajStrings.tr.uiKilometreIstegeBagli,
                km,
                number: _Numeric.whole,
                min: 0,
                max: DomainRules.maxOdometerKm,
                suffix: 'km',
                onChanged: draft,
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(GarajStrings.tr.uiTamDepo),
                subtitle: Text(
                  GarajStrings.tr.uiAractakiYakitSeviyesiniDegistirmez,
                ),
                value: full,
                onChanged: (v) => setState(() => full = v),
              ),
              const SizedBox(height: 16),
              field(
                GarajStrings.tr.uiNotIstegeBagli,
                notes,
                lines: 3,
                maxLength: DomainRules.maxNoteLength,
                onChanged: draft,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ServiceForm extends ConsumerStatefulWidget {
  const _ServiceForm({this.record});
  final ServiceRecord? record;
  @override
  ConsumerState<_ServiceForm> createState() => _ServiceFormState();
}

class _ServiceFormState extends ConsumerState<_ServiceForm>
    with _FormActions<_ServiceForm> {
  /// The version the form opened on; the save is what differs from it.
  ServiceRecord? _opened;
  @override
  String get draftKey =>
      'service:${widget.record?.vehicleId ?? ref.read(garageProvider).activeVehicle?.id}:${widget.record?.id ?? 'new'}';
  @override
  Map<String, TextEditingController> get draftFields => {
    'title': title,
    'km': km,
    'workshop': workshop,
    'amount': amount,
    'notes': notes,
    'part': part,
    'partCost': partCost,
  };
  @override
  Map<String, dynamic> get draftExtra => {
    'type': type,
    'resets': resets,
    'date': date.toIso8601String(),
    'parts': parts.map((p) => p.toJson()).toList(),
  };
  @override
  void restoreExtra(Map<String, dynamic> d) {
    type = d['type'] as String? ?? type;
    resets = d['resets'] == true;
    date = DateTime.tryParse(d['date'] as String? ?? '') ?? date;
    parts = (d['parts'] as List? ?? [])
        .map((p) => ServicePart.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList();
  }

  final title = TextEditingController(),
      km = TextEditingController(),
      workshop = TextEditingController(),
      amount = TextEditingController(),
      notes = TextEditingController(),
      part = TextEditingController(),
      partCost = TextEditingController();
  String type = 'periodic';
  bool resets = true;
  DateTime date = clock.now();
  List<ServicePart> parts = [];
  @override
  void initState() {
    super.initState();
    final r = widget.record == null
        ? null
        : ref.read(garageProvider.notifier).latest(widget.record!);
    queuedShown = !identical(r, widget.record);
    _opened = r;
    if (r != null) {
      title.text = r.title;
      km.text = r.km?.toString() ?? '';
      workshop.text = r.workshop;
      amount.text = _decimal(r.totalCostKurus, 100);
      notes.text = r.notes;
      type = r.type;
      resets = r.resetsInterval;
      date = r.performedOn;
      parts = [...r.parts];
    } else {
      title.text = GarajStrings.tr.uiPeriyodikBakim;
    }
  }

  @override
  void dispose() {
    for (final c in [title, km, workshop, amount, notes, part, partCost]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    queuedShown: queuedShown,
    title: widget.record == null
        ? GarajStrings.tr.uiBakimEkle
        : GarajStrings.tr.uiBakimiDuzenle,
    busy: busy,
    error: error,
    onDelete: widget.record == null
        ? null
        : () => delete('service', widget.record!.id),
    onSave: () => submit(() async {
      final v = ref.read(garageProvider).activeVehicle;
      if (v == null) return;
      if (parts.fold(0, (n, p) => n + p.costKurus) > _money(amount) &&
          _money(amount) > 0) {
        throw Exception(
          GarajStrings.tr.uiParcaTutarlariFaturaToplaminiAsiyorTutarlari,
        );
      }
      await ref
          .read(garageProvider.notifier)
          .saveService(
            ServiceRecord(
              id: widget.record?.id ?? _uuid.v4(),
              vehicleId: v.id,
              performedOn: date,
              title: title.text.trim(),
              km: km.text.isEmpty ? null : _int(km),
              type: type,
              workshop: workshop.text.trim(),
              totalCostKurus: _money(amount),
              notes: notes.text.trim(),
              resetsInterval: resets,
              parts: parts,
              version: widget.record?.version ?? 1,
            ),
            shown: _opened,
          );
    }),
    children: [
      Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            select(
              GarajStrings.tr.uiBakimTuru,
              type,
              serviceLabels,
              (v) => setState(() {
                type = v;
                resets = v == 'periodic';
                if (widget.record == null) title.text = serviceLabels[v]!;
              }),
            ),
            field(
              GarajStrings.tr.uiBaslik,
              title,
              required: true,
              maxLength: DomainRules.maxTitleLength,
            ),
            pair(
              dateField(
                GarajStrings.tr.uiBakimTarihi,
                date,
                (d) => setState(() => date = d),
              ),
              field(
                GarajStrings.tr.uiKilometreIstegeBagli,
                km,
                number: _Numeric.whole,
                min: 0,
                max: DomainRules.maxOdometerKm,
                suffix: 'km',
              ),
            ),
            field(
              GarajStrings.tr.uiServisUsta,
              workshop,
              maxLength: DomainRules.maxTitleLength,
            ),
            SectionHeading(GarajStrings.tr.uiDegisenParcalar),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  [
                        GarajStrings.tr.uiMotorYagi,
                        GarajStrings.tr.uiYagFiltresi,
                        GarajStrings.tr.uiHavaFiltresi,
                        GarajStrings.tr.uiPolenFiltresi,
                        GarajStrings.tr.uiFrenBalatasi,
                        GarajStrings.tr.uiAku,
                        'Lastik',
                      ]
                      .map(
                        (s) => ActionChip(
                          label: Text(s),
                          onPressed: () => setState(
                            () => parts.add(
                              ServicePart(id: _uuid.v4(), label: s),
                            ),
                          ),
                        ),
                      )
                      .toList(),
            ),
            const SizedBox(height: 16),
            ...parts.map(
              (p) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.build_outlined,
                  color: context.palette.accent,
                  size: 20,
                ),
                title: Text(p.label),
                subtitle: p.costKurus > 0 ? Text(money(p.costKurus)) : null,
                trailing: IconButton(
                  tooltip: GarajStrings.tr.uiParcayiKaldir,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => parts.remove(p)),
                ),
              ),
            ),
            field(
              GarajStrings.tr.uiOzelParcaAdi,
              part,
              maxLength: DomainRules.maxTitleLength,
            ),
            field(
              GarajStrings.tr.uiParcaTutariIstegeBagli,
              partCost,
              number: _Numeric.money,
              suffix: '₺',
            ),
            OutlinedButton.icon(
              onPressed: () {
                // The cost field is cleared once the part is added, so an
                // unreadable cost must stop here instead of becoming 0 ₺.
                if (partCost.text.trim().isNotEmpty &&
                    parseTurkishMoney(partCost.text) == null) {
                  setState(() => error = GarajStrings.tr.uiGecerliBirSayiGirin);
                  return;
                }
                if (part.text.trim().isNotEmpty) {
                  setState(() {
                    parts.add(
                      ServicePart(
                        id: _uuid.v4(),
                        label: part.text.trim(),
                        costKurus: _money(partCost),
                      ),
                    );
                    part.clear();
                    partCost.clear();
                  });
                }
              },
              icon: const Icon(Icons.add),
              label: Text(GarajStrings.tr.uiParcayiEkle),
            ),
            SectionHeading(GarajStrings.tr.uiOdeme),
            field(
              GarajStrings.tr.uiFaturaToplami,
              amount,
              number: _Numeric.money,
              suffix: '₺',
            ),
            InfoNote(
              GarajStrings.tr.uiParcaTutarlariToplamMasrafaYenidenEklenmez,
            ),
            const SizedBox(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: resets,
              onChanged: (v) => setState(() => resets = v),
              title: Text(GarajStrings.tr.uiPeriyodikBakimSayaciniSifirla),
            ),
            const SizedBox(height: 16),
            field(
              GarajStrings.tr.uiNot,
              notes,
              lines: 3,
              maxLength: DomainRules.maxNoteLength,
            ),
          ],
        ),
      ),
    ],
  );
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm({this.expense});
  final Expense? expense;
  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm>
    with _FormActions<_ExpenseForm> {
  /// The version the form opened on; the save is what differs from it.
  Expense? _opened;
  @override
  String get draftKey =>
      'expense:${widget.expense?.vehicleId ?? ref.read(garageProvider).activeVehicle?.id}:${widget.expense?.id ?? 'new'}';
  @override
  Map<String, TextEditingController> get draftFields => {
    'title': title,
    'amount': amount,
    'notes': notes,
  };
  @override
  Map<String, dynamic> get draftExtra => {
    'category': category,
    'date': date.toIso8601String(),
  };
  @override
  void restoreExtra(Map<String, dynamic> d) {
    category = d['category'] as String? ?? category;
    date = DateTime.tryParse(d['date'] as String? ?? '') ?? date;
  }

  final title = TextEditingController(),
      amount = TextEditingController(),
      notes = TextEditingController();
  String category = 'other';
  DateTime date = clock.now();
  @override
  void initState() {
    super.initState();
    final e = widget.expense == null
        ? null
        : ref.read(garageProvider.notifier).latest(widget.expense!);
    queuedShown = !identical(e, widget.expense);
    _opened = e;
    if (e != null) {
      title.text = e.title;
      amount.text = _decimal(e.amountKurus, 100);
      notes.text = e.notes;
      category = e.category;
      date = e.spentOn;
    }
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    queuedShown: queuedShown,
    title: widget.expense == null
        ? GarajStrings.tr.uiMasrafEkle
        : GarajStrings.tr.uiMasrafiDuzenle,
    busy: busy,
    error: error,
    onDelete: widget.expense == null
        ? null
        : () => delete('expense', widget.expense!.id),
    onSave: () => submit(() async {
      if (_money(amount) <= 0) {
        throw Exception(GarajStrings.tr.uiSifirdanBuyukBirTutarGirin);
      }
      final v = ref.read(garageProvider).activeVehicle;
      if (v == null) return;
      await ref
          .read(garageProvider.notifier)
          .saveExpense(
            Expense(
              id: widget.expense?.id ?? _uuid.v4(),
              vehicleId: v.id,
              spentOn: date,
              category: category,
              amountKurus: _money(amount),
              title: title.text.trim(),
              notes: notes.text.trim(),
              version: widget.expense?.version ?? 1,
            ),
            shown: _opened,
          );
    }),
    children: [
      Form(
        key: formKey,
        child: Column(
          children: [
            select(
              GarajStrings.tr.uiKategori,
              category,
              Map.fromEntries(
                categoryLabels.entries.where(
                  (e) => e.key != 'fuel' && e.key != 'service',
                ),
              ),
              (v) => setState(() => category = v),
            ),
            field(
              GarajStrings.tr.uiAciklama,
              title,
              required: true,
              maxLength: DomainRules.maxTitleLength,
              hint: GarajStrings.tr.uiOrnYillikTrafikSigortasi,
            ),
            pair(
              field(
                GarajStrings.tr.uiTutar,
                amount,
                required: true,
                number: _Numeric.money,
                suffix: '₺',
              ),
              dateField(
                GarajStrings.tr.uiTarih,
                date,
                (d) => setState(() => date = d),
              ),
            ),
            field(
              GarajStrings.tr.uiNot,
              notes,
              lines: 3,
              maxLength: DomainRules.maxNoteLength,
            ),
            InfoNote(
              GarajStrings.tr.uiYakitVeBakimMasraflariKendiKayitlarindan,
              tone: Tone.accent,
            ),
          ],
        ),
      ),
    ],
  );
}

class _KmForm extends ConsumerStatefulWidget {
  const _KmForm();
  @override
  ConsumerState<_KmForm> createState() => _KmFormState();
}

class _KmFormState extends ConsumerState<_KmForm> with _FormActions<_KmForm> {
  @override
  String get draftKey =>
      'reading:${ref.read(garageProvider).activeVehicle?.id}';
  @override
  Map<String, TextEditingController> get draftFields => {'km': km};
  @override
  Map<String, dynamic> get draftExtra => {'date': date.toIso8601String()};
  @override
  void restoreExtra(Map<String, dynamic> d) {
    date = DateTime.tryParse(d['date'] as String? ?? '') ?? date;
  }

  final km = TextEditingController();
  DateTime date = clock.now();
  @override
  void initState() {
    super.initState();
    km.text = '${ref.read(garageProvider).currentKm}';
  }

  @override
  void dispose() {
    km.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    title: GarajStrings.tr.uiKilometreyiGuncelle,
    busy: busy,
    error: error,
    onSave: () => submit(
      () => ref.read(garageProvider.notifier).updateKm(_int(km), readOn: date),
    ),
    children: [
      Form(
        key: formKey,
        child: Column(
          children: [
            const CarIllustration(),
            const SizedBox(height: 20),
            field(
              GarajStrings.tr.uiGostergePanelindekiKilometre,
              km,
              required: true,
              number: _Numeric.whole,
              min: 0,
              max: DomainRules.maxOdometerKm,
              suffix: 'km',
            ),
            dateField(
              GarajStrings.tr.uiOkumaTarihi,
              date,
              (d) => setState(() => date = d),
            ),
            InfoNote(
              GarajStrings.tr.uiGecmisTarihliOkumalarGuncelKilometreniDusurmez,
            ),
          ],
        ),
      ),
    ],
  );
}

class _IssueForm extends ConsumerStatefulWidget {
  const _IssueForm();
  @override
  ConsumerState<_IssueForm> createState() => _IssueFormState();
}

class _IssueFormState extends ConsumerState<_IssueForm>
    with _FormActions<_IssueForm> {
  @override
  String get draftKey => 'issue:${ref.read(garageProvider).activeVehicle?.id}';
  @override
  Map<String, TextEditingController> get draftFields => {'title': title};
  @override
  Map<String, dynamic> get draftExtra => {'severity': severity};
  @override
  void restoreExtra(Map<String, dynamic> d) {
    severity = d['severity'] as String? ?? severity;
  }

  final title = TextEditingController();
  String severity = 'warning';
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormPage(
    title: GarajStrings.tr.uiIhtiyacSorunEkle,
    busy: busy,
    error: error,
    onSave: () => submit(() async {
      final v = ref.read(garageProvider).activeVehicle;
      if (v != null) {
        await ref
            .read(garageProvider.notifier)
            .saveIssue(
              VehicleIssue(
                id: _uuid.v4(),
                vehicleId: v.id,
                title: title.text.trim(),
                severity: severity,
              ),
            );
      }
    }),
    children: [
      Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              GarajStrings.tr.uiSikKullanilanlar,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  [
                        GarajStrings.tr.uiSilecekSuyuAz,
                        GarajStrings.tr.uiLastikBasinci,
                        GarajStrings.tr.uiYagSeviyesi,
                        GarajStrings.tr.uiArizaLambasi,
                        GarajStrings.tr.uiFrenBalatasi,
                        GarajStrings.tr.uiAku,
                        'AdBlue',
                        GarajStrings.tr.uiSogutmaSuyu,
                      ]
                      .map(
                        (s) => ActionChip(
                          label: Text(s),
                          onPressed: () => setState(() => title.text = s),
                        ),
                      )
                      .toList(),
            ),
            const SizedBox(height: 24),
            field(
              GarajStrings.tr.uiIhtiyacVeyaSorun,
              title,
              required: true,
              maxLength: DomainRules.maxTitleLength,
              lines: 2,
            ),
            select(GarajStrings.tr.uiOnem, severity, {
              'info': GarajStrings.tr.uiBilgi,
              'warning': GarajStrings.tr.uiKontrolGerekli,
              'critical': GarajStrings.tr.uiOncelikli,
            }, (v) => setState(() => severity = v)),
            InfoNote(GarajStrings.tr.uiSorunCozulduOlarakIsaretleyeneKadarOzet),
          ],
        ),
      ),
    ],
  );
}
