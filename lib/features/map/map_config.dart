/// Provedor dos tiles do mapa, escolhido na compilação.
///
/// ATENÇÃO, TROCAR ANTES DE PUBLICAR NA LOJA: o padrão é o servidor público do
/// OpenStreetMap (`tile.openstreetmap.org`), que a política de uso dele
/// (https://operations.osmfoundation.org/policies/tiles/) trata como melhor
/// esforço, sem garantia de disponibilidade, e que pode ser bloqueado sem aviso
/// em uso intenso; app comercial deve usar provedor com contrato ou servidor
/// próprio. Decisão do dono (05/11/2026): OSM só em desenvolvimento. Para
/// trocar, compile com:
///
///   flutter build apk --dart-define=MAP_TILE_URL=https://provedor/{z}/{x}/{y}.png
///       --dart-define=MAP_ATTRIBUTION="© Provedor, © OpenStreetMap contributors"
///
/// A atribuição aparece sempre na tela do mapa; ajuste o texto ao que o novo
/// provedor exigir.
class MapConfig {
  const MapConfig._();

  static const tileUrl = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  static const attribution = String.fromEnvironment(
    'MAP_ATTRIBUTION',
    defaultValue: '© OpenStreetMap contributors',
  );

  /// Onde baixar o pacote de mapa de cada UF (`{uf}` vira a sigla), para uso sem
  /// sinal. Vazio por padrão: a hospedagem ainda não existe e publicar é
  /// decisão do dono. Compile com
  /// `--dart-define=MAP_PACK_URL_TEMPLATE=https://host/mapas/{uf}.pmtiles`.
  static const packUrlTemplate = String.fromEnvironment('MAP_PACK_URL_TEMPLATE');

  /// Identifica o app nas requisições de tile (a política do OSM bloqueia
  /// o identificador genérico).
  static const userAgentPackageName = 'br.com.safralogic.safralogic_mobile';

  /// Zoom da prévia na ficha: z18 em área rural devolve tile quase vazio
  /// (medição registrada no web, `centroideUf.ts`); 14 mostra estradas e rios.
  static const previewZoom = 14.0;
  static const pickerZoom = 15.0;
  static const maxZoom = 18.0;
}
