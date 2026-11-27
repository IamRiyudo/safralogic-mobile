/// Situação da resposta; qualquer coisa diferente de [available] nunca quer dizer
/// "lavoura saudável" (`DisponibilidadeVigor` do web).
enum VigorAvailability { available, disabled, noLocation, unavailable }

/// Qualidade da imagem sobre o quadrado lido. Só a [clear] entra na leitura.
enum ImageQuality { clear, cloudy, unreliable }

enum VigorIndex { ndvi, evi }

DateTime _day(Object? iso) {
  final d = DateTime.tryParse('$iso');
  return d == null ? DateTime.utc(1970) : DateTime.utc(d.year, d.month, d.day);
}

double _number(Object? v) => v is num ? v.toDouble() : 0;

/// Uma imagem de satélite sobre o quadrado lido (`ImagemVigor` do web).
class VigorImage {
  const VigorImage({
    required this.date,
    required this.ndvi,
    required this.evi,
    required this.quality,
    required this.pixels,
  });

  final DateTime date;
  final double ndvi;
  final double evi;
  final ImageQuality quality;

  /// Quantos pixels de 10 m entraram na média.
  final int pixels;

  double value(VigorIndex index) => index == VigorIndex.ndvi ? ndvi : evi;

  factory VigorImage.fromJson(Map<String, dynamic> j) => VigorImage(
    date: _day(j['date']),
    ndvi: _number(j['ndvi']),
    evi: _number(j['evi']),
    quality: switch (j['quality']) {
      'CLEAR' => ImageQuality.clear,
      'CLOUDY' => ImageQuality.cloudy,
      _ => ImageQuality.unreliable,
    },
    pixels: (j['pixels'] as num?)?.toInt() ?? 0,
  );
}

/// As imagens de uma safra (`PeriodoVigor` do web).
class VigorPeriod {
  const VigorPeriod({
    required this.label,
    required this.start,
    required this.end,
    required this.partial,
    required this.scenesTotal,
    required this.scenesRead,
    required this.scenesFailed,
    required this.observations,
  });

  final String label;
  final DateTime start;
  final DateTime end;

  /// Verdadeiro enquanto o servidor ainda lê parte das imagens.
  final bool partial;
  final int scenesTotal;
  final int scenesRead;
  final int scenesFailed;
  final List<VigorImage> observations;

  VigorPeriod copyWith({String? label, List<VigorImage>? observations}) =>
      VigorPeriod(
        label: label ?? this.label,
        start: start,
        end: end,
        partial: partial,
        scenesTotal: scenesTotal,
        scenesRead: scenesRead,
        scenesFailed: scenesFailed,
        observations: observations ?? this.observations,
      );

  factory VigorPeriod.fromJson(Map<String, dynamic> j) => VigorPeriod(
    label: (j['label'] ?? '') as String,
    start: _day(j['start']),
    end: _day(j['end']),
    partial: j['partial'] == true,
    scenesTotal: (j['scenesTotal'] as num?)?.toInt() ?? 0,
    scenesRead: (j['scenesRead'] as num?)?.toInt() ?? 0,
    scenesFailed: (j['scenesFailed'] as num?)?.toInt() ?? 0,
    observations: [
      for (final o in (j['observations'] as List? ?? const []))
        VigorImage.fromJson(o as Map<String, dynamic>),
    ],
  );
}

/// O quadrado que o satélite leu em volta do ponto do talhão. A conta é do
/// servidor; o app só desenha.
class VigorReadingArea {
  const VigorReadingArea({
    required this.sideMeters,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double sideMeters;
  final double south;
  final double west;
  final double north;
  final double east;

  factory VigorReadingArea.fromJson(Map<String, dynamic> j) => VigorReadingArea(
    sideMeters: _number(j['sideMeters']),
    south: _number(j['south']),
    west: _number(j['west']),
    north: _number(j['north']),
    east: _number(j['east']),
  );
}

class VigorSource {
  const VigorSource({required this.name, required this.resolutionMeters});

  final String name;
  final int resolutionMeters;
}

/// Resposta de `GET /ndvi/fields/{id}/series` (`SerieVigor` do web).
class VigorSeries {
  const VigorSeries({
    required this.availability,
    required this.reason,
    required this.source,
    required this.readingArea,
    required this.current,
    required this.previous,
  });

  final VigorAvailability availability;
  final String? reason;
  final VigorSource source;
  final VigorReadingArea? readingArea;
  final VigorPeriod? current;
  final VigorPeriod? previous;

  VigorSeries copyWith({
    VigorPeriod? current,
    VigorPeriod? previous,
    bool clearPrevious = false,
  }) => VigorSeries(
    availability: availability,
    reason: reason,
    source: source,
    readingArea: readingArea,
    current: current ?? this.current,
    previous: clearPrevious ? null : (previous ?? this.previous),
  );

  factory VigorSeries.fromJson(Map<String, dynamic> j) {
    final source = j['source'] as Map<String, dynamic>? ?? const {};
    final area = j['readingArea'];
    final current = j['current'];
    final previous = j['previous'];
    return VigorSeries(
      availability: switch (j['availability']) {
        'AVAILABLE' => VigorAvailability.available,
        'DISABLED' => VigorAvailability.disabled,
        'NO_LOCATION' => VigorAvailability.noLocation,
        _ => VigorAvailability.unavailable,
      },
      reason: j['reason'] as String?,
      source: VigorSource(
        name: (source['name'] ?? '') as String,
        resolutionMeters: (source['resolutionMeters'] as num?)?.toInt() ?? 0,
      ),
      readingArea: area is Map<String, dynamic>
          ? VigorReadingArea.fromJson(area)
          : null,
      current: current is Map<String, dynamic>
          ? VigorPeriod.fromJson(current)
          : null,
      previous: previous is Map<String, dynamic>
          ? VigorPeriod.fromJson(previous)
          : null,
    );
  }
}
