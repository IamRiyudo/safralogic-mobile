import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Por que a posição do aparelho não veio.
enum LocationProblem { permissionDenied, permissionDeniedForever, serviceOff, timeout, failed }

sealed class LocationResult {
  const LocationResult();
}

class LocationFound extends LocationResult {
  const LocationFound(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class LocationFailure extends LocationResult {
  const LocationFailure(this.problem);
  final LocationProblem problem;
}

/// A posição do aparelho. A tela depende só disto; o plugin fica na borda
/// ([GeolocatorDeviceLocation]) e o teste injeta um falso.
abstract interface class DeviceLocation {
  /// Nunca lança: todo problema volta como [LocationFailure].
  Future<LocationResult> locate();

  /// Abre o ajuste certo do sistema para o [problem].
  Future<void> openSettings(LocationProblem problem);
}

/// GPS do aparelho via `geolocator`. Funciona sem internet: o satélite não
/// depende de sinal de dados.
class GeolocatorDeviceLocation implements DeviceLocation {
  const GeolocatorDeviceLocation({this.timeLimit = const Duration(seconds: 20)});

  final Duration timeLimit;

  @override
  Future<LocationResult> locate() async {
    try {
      // A permissão vem primeiro: no Android o pedido vale mesmo com o GPS desligado.
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationFailure(LocationProblem.permissionDeniedForever);
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
        return const LocationFailure(LocationProblem.permissionDenied);
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationFailure(LocationProblem.serviceOff);
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeLimit),
      );
      return LocationFound(p.latitude, p.longitude);
    } on TimeoutException {
      return const LocationFailure(LocationProblem.timeout);
    } on LocationServiceDisabledException {
      return const LocationFailure(LocationProblem.serviceOff);
    } on PermissionDeniedException {
      return const LocationFailure(LocationProblem.permissionDenied);
    } on Exception {
      return const LocationFailure(LocationProblem.failed);
    }
  }

  @override
  Future<void> openSettings(LocationProblem problem) async {
    if (problem == LocationProblem.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
