import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../app_scope.dart';
import '../agenda/models.dart';
import '../map/device_location.dart';
import '../map/location_form_page.dart';
import 'field_repository.dart';

/// Marcar o ponto do talhão (`PontoDoTalhaoDialog` do web): dele o satélite lê o
/// vigor da lavoura. Devolve o [Field] atualizado. O ponto grava no aparelho e sobe
/// pela fila de envio, como a localização da fazenda.
class FieldPointPage extends StatelessWidget {
  const FieldPointPage({
    super.key,
    required this.field,
    this.farm,
    this.repository,
    this.location = const GeolocatorDeviceLocation(),
  });

  final Field field;

  /// Centra o mapa na sede quando o talhão ainda não tem ponto.
  final Farm? farm;
  final FieldRepository? repository;

  /// Troca nos testes; em produção é o GPS do aparelho.
  final DeviceLocation location;

  @override
  Widget build(BuildContext context) {
    final farmLat = farm?.latitude;
    final farmLon = farm?.longitude;
    final center = farmLat != null && farmLon != null
        ? LatLng(farmLat, farmLon)
        : null;
    return LocationFormPage<Field>(
      title: 'Marcar o ponto do talhão',
      sectionDescription: 'Toque no meio da lavoura, longe da borda, de estrada e de mata: o satélite lê um quadrado em volta do ponto, de até 50 m de lado.',
      saveLabel: 'Salvar ponto',
      purpose: 'salvar o ponto',
      discardWhat: 'o ponto',
      savedMessage: 'Ponto do talhão salvo',
      savedDescription: field.identification,
      failureMessage: 'Não foi possível salvar o ponto.',
      initialLatitude: field.latitude,
      initialLongitude: field.longitude,
      stateCode: farm?.state,
      center: center,
      notice: center == null && !field.hasLocation
          ? 'Fazenda sem localização: procure o talhão no mapa.'
          : null,
      location: location,
      save: (latitude, longitude) =>
          (repository ?? FieldRepository(AppScope.of(context).local))
              .saveLocation(field.id, latitude: latitude, longitude: longitude),
    );
  }
}
