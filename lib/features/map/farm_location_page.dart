import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../farms/farm_models.dart';
import '../farms/farms_repository.dart';
import 'device_location.dart';
import 'location_form_page.dart';

export 'coordinate_format.dart';
export 'location_form_page.dart'
    show locationProblemAction, locationProblemMessage;

/// Marcar a localização da fazenda (`LocalizacaoDialog` do web). Devolve a
/// [FarmDetails] atualizada.
class FarmLocationPage extends StatelessWidget {
  const FarmLocationPage({
    super.key,
    required this.farm,
    this.repository,
    this.location = const GeolocatorDeviceLocation(),
  });

  final FarmDetails farm;
  final FarmsRepository? repository;

  /// Troca nos testes; em produção é o GPS do aparelho.
  final DeviceLocation location;

  @override
  Widget build(BuildContext context) {
    return LocationFormPage<FarmDetails>(
      title: 'Localização da fazenda',
      sectionDescription:
          'Toque no mapa para marcar a sede, ou digite a coordenada.',
      saveLabel: 'Salvar localização',
      purpose: 'salvar a localização',
      discardWhat: 'a localização',
      savedMessage: 'Localização salva',
      savedDescription: farm.name,
      failureMessage: 'Não foi possível salvar a localização.',
      initialLatitude: farm.latitude,
      initialLongitude: farm.longitude,
      stateCode: farm.state,
      location: location,
      // O escopo só é lido ao salvar, como antes: a tela abre sem ele nos testes de campos.
      save: (latitude, longitude) =>
          (repository ?? FarmsRepository(AppScope.of(context).local))
              .saveLocation(farm.id, latitude: latitude, longitude: longitude),
    );
  }
}
