import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../common/error_text.dart';
import '../registers/register_form_layout.dart';
import 'coordinate_format.dart';
import 'device_location.dart';
import 'farm_map.dart';

export 'coordinate_format.dart';

/// Texto de cada problema: o que houve e o que a pessoa pode fazer. Digitar
/// a coordenada é sempre uma saída.
String locationProblemMessage(LocationProblem p) => switch (p) {
  LocationProblem.permissionDenied => 'O app não tem permissão para ver sua posição. Toque em "Tentar de novo" e permita, ou digite a latitude e a longitude.',
  LocationProblem.permissionDeniedForever => 'A permissão de localização foi bloqueada. Libere nos ajustes do aparelho, ou digite a latitude e a longitude.',
  LocationProblem.serviceOff => 'O GPS do aparelho está desligado. Ligue a localização, ou digite a latitude e a longitude.',
  LocationProblem.timeout => 'Não deu para achar sua posição a tempo. Vá para um lugar aberto e tente de novo, ou digite a latitude e a longitude.',
  LocationProblem.failed => 'Não foi possível obter sua posição. Tente de novo, ou digite a latitude e a longitude.',
};

String locationProblemAction(LocationProblem p) => switch (p) {
  LocationProblem.permissionDeniedForever => 'Abrir ajustes do app',
  LocationProblem.serviceOff => 'Ligar a localização',
  _ => 'Tentar de novo',
};

/// Marcar um ponto no mapa (`LocalizacaoDialog` da fazenda e `PontoDoTalhaoDialog`
/// do talhão no web): toque no mapa ou digite a latitude e a longitude, ou "Usar
/// minha localização" (GPS do aparelho, que funciona sem sinal de internet). Só
/// salva ao tocar no botão de salvar. O que muda de uma tela para outra (títulos,
/// o que grava e a mensagem do aviso) vem de fora; devolve o que [save] devolveu.
class LocationFormPage<T> extends StatefulWidget {
  const LocationFormPage({
    super.key,
    required this.title,
    required this.sectionDescription,
    required this.saveLabel,
    required this.purpose,
    required this.discardWhat,
    required this.savedMessage,
    required this.failureMessage,
    required this.save,
    this.savedDescription,
    this.initialLatitude,
    this.initialLongitude,
    this.stateCode,
    this.center,
    this.notice,
    this.location = const GeolocatorDeviceLocation(),
  });

  final String title;
  final String sectionDescription;
  final String saveLabel;
  final String purpose;
  final String discardWhat;
  final String savedMessage;
  final String? savedDescription;
  final String failureMessage;
  final double? initialLatitude;
  final double? initialLongitude;
  final String? stateCode;

  /// Onde centrar o mapa enquanto não há ponto (a sede da fazenda, no talhão).
  final LatLng? center;

  /// Aviso escrito acima do mapa (fazenda sem localização).
  final String? notice;

  /// Grava o ponto e devolve o registro atualizado.
  final Future<T> Function(double latitude, double longitude) save;

  /// Troca nos testes; em produção é o GPS do aparelho.
  final DeviceLocation location;

  @override
  State<LocationFormPage<T>> createState() => _LocationFormPageState<T>();
}

class _LocationFormPageState<T> extends State<LocationFormPage<T>> {
  final _form = GlobalKey<FormState>();
  late final _lat = TextEditingController(
    text: widget.initialLatitude == null
        ? ''
        : formatCoordinate(widget.initialLatitude!),
  );
  late final _lon = TextEditingController(
    text: widget.initialLongitude == null
        ? ''
        : formatCoordinate(widget.initialLongitude!),
  );

  bool _saving = false;
  bool _saved = false;
  bool _locating = false;
  LocationProblem? _locationProblem;
  String? _error;

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    super.dispose();
  }

  double? get _latValue => parseCoordinate(_lat.text);
  double? get _lonValue => parseCoordinate(_lon.text);

  bool get _valid {
    final la = _latValue;
    final lo = _lonValue;
    return la != null && lo != null && la.abs() <= 90 && lo.abs() <= 180;
  }

  LatLng? get _point => _valid ? LatLng(_latValue!, _lonValue!) : null;

  bool get _dirty =>
      !_saved &&
      (_latValue != widget.initialLatitude ||
          _lonValue != widget.initialLongitude);

  /// Diz qual das duas coordenadas falta ou está fora do intervalo.
  List<String> get _missing {
    final la = _latValue;
    final lo = _lonValue;
    return [
      if (la == null || la.abs() > 90) 'a latitude',
      if (lo == null || lo.abs() > 180) 'a longitude',
    ];
  }

  void _pick(LatLng p) => setState(() {
    _lat.text = formatCoordinate(p.latitude);
    _lon.text = formatCoordinate(p.longitude);
  });

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationProblem = null;
    });
    final result = await widget.location.locate();
    if (!mounted) return;
    switch (result) {
      case LocationFound(:final latitude, :final longitude):
        setState(() {
          _locating = false;
          _pick(LatLng(latitude, longitude));
        });
      case LocationFailure(:final problem):
        setState(() {
          _locating = false;
          _locationProblem = problem;
        });
    }
  }

  Future<void> _locationAction(LocationProblem problem) async {
    switch (problem) {
      case LocationProblem.permissionDeniedForever ||
          LocationProblem.serviceOff:
        await widget.location.openSettings(problem);
      case LocationProblem.permissionDenied ||
          LocationProblem.timeout ||
          LocationProblem.failed:
        await _useMyLocation();
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final toast = AppToast.of(context);
    try {
      final saved = await widget.save(_latValue!, _lonValue!);
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show(widget.savedMessage, description: widget.savedDescription);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, widget.failureMessage);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: widget.title,
      formKey: _form,
      missingItems: _missing,
      purpose: widget.purpose,
      saveLabel: widget.saveLabel,
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: widget.discardWhat,
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Ponto no mapa',
          description: widget.sectionDescription,
          children: [
            if (widget.notice case final notice?)
              Text(
                notice,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.textoSecundario),
              ),
            FarmMap(
              point: _point,
              center: widget.center,
              stateCode: widget.stateCode,
              height: 300,
              onPick: _pick,
            ),
            OutlinedButton.icon(
              onPressed: _locating ? null : _useMyLocation,
              icon: _locating
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.locateFixed, size: 18),
              label: Text(
                _locating
                    ? 'Buscando sua posição...'
                    : 'Usar minha localização',
              ),
            ),
            if (_locationProblem case final problem?)
              AppAlert(
                kind: AlertKind.warning,
                icon: LucideIcons.mapPinOff,
                message: locationProblemMessage(problem),
                actionLabel: locationProblemAction(problem),
                onAction: () => _locationAction(problem),
              ),
            labeled(
              'Latitude',
              AppTextField(
                controller: _lat,
                hint: '-13,452134',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = parseCoordinate(v);
                  if (n == null) return 'Digite a latitude, como -13,452134.';
                  if (n.abs() > 90) {
                    return 'A latitude deve estar entre -90 e 90 graus.';
                  }
                  return null;
                },
              ),
            ),
            labeled(
              'Longitude',
              AppTextField(
                controller: _lon,
                hint: '-56,089201',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = parseCoordinate(v);
                  if (n == null) return 'Digite a longitude, como -56,089201.';
                  if (n.abs() > 180) {
                    return 'A longitude deve estar entre -180 e 180 graus.';
                  }
                  return null;
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
