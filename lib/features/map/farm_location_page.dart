import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../app_scope.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../common/error_text.dart';
import '../farms/farm_models.dart';
import '../farms/farms_repository.dart';
import '../registers/register_form_layout.dart';
import 'farm_map.dart';

/// "-13,452134" -> -13.452134; aceita vírgula ou ponto. Nulo se não for número.
double? parseCoordinate(String raw) => double.tryParse(raw.trim().replaceAll(',', '.'));

String formatCoordinate(double v) => v.toStringAsFixed(6).replaceAll('.', ',');

/// Marcar a localização da fazenda (`LocalizacaoDialog` do web): toque no mapa
/// ou digite a latitude e a longitude. Só salva ao tocar em "Salvar localização".
/// Devolve a [FarmDetails] atualizada.
///
/// "Usar minha posição" não entrou: pede o pacote `geolocator`, que ainda não
/// está no `pubspec.yaml`.
class FarmLocationPage extends StatefulWidget {
  const FarmLocationPage({super.key, required this.farm, this.repository});

  final FarmDetails farm;
  final FarmsRepository? repository;

  @override
  State<FarmLocationPage> createState() => _FarmLocationPageState();
}

class _FarmLocationPageState extends State<FarmLocationPage> {
  final _form = GlobalKey<FormState>();
  late final _lat = TextEditingController(
    text: widget.farm.latitude == null ? '' : formatCoordinate(widget.farm.latitude!),
  );
  late final _lon = TextEditingController(
    text: widget.farm.longitude == null ? '' : formatCoordinate(widget.farm.longitude!),
  );

  bool _saving = false;
  bool _saved = false;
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
      (_latValue != widget.farm.latitude || _lonValue != widget.farm.longitude);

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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = widget.repository ?? FarmsRepository(dio: AppScope.of(context).api.dio);
    final toast = AppToast.of(context);
    try {
      final saved = await repo.saveLocation(
        widget.farm.id,
        latitude: _latValue!,
        longitude: _lonValue!,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      toast.show('Localização salva', description: widget.farm.name);
      Navigator.of(context).pop(saved);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorText(e, 'Não foi possível salvar a localização.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: 'Localização da fazenda',
      formKey: _form,
      missingItems: _missing,
      purpose: 'salvar a localização',
      saveLabel: 'Salvar localização',
      onSave: _save,
      saving: _saving,
      dirty: _dirty,
      discardWhat: 'a localização',
      error: _error,
      sections: [
        RegisterSection(
          number: 1,
          title: 'Ponto no mapa',
          description: 'Toque no mapa para marcar a sede, ou digite a coordenada.',
          children: [
            FarmMap(
              point: _point,
              stateCode: widget.farm.state,
              height: 300,
              onPick: _pick,
            ),
            labeled(
              'Latitude',
              AppTextField(
                controller: _lat,
                hint: '-13,452134',
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = parseCoordinate(v);
                  if (n == null) return 'Digite a latitude, como -13,452134.';
                  if (n.abs() > 90) return 'A latitude deve estar entre -90 e 90 graus.';
                  return null;
                },
              ),
            ),
            labeled(
              'Longitude',
              AppTextField(
                controller: _lon,
                hint: '-56,089201',
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = parseCoordinate(v);
                  if (n == null) return 'Digite a longitude, como -56,089201.';
                  if (n.abs() > 180) return 'A longitude deve estar entre -180 e 180 graus.';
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
