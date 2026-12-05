import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:app_razor/app_config/const/app_endpoints.dart';
import 'package:app_razor/functions/http_cache.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/politica_agendamento_model.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:muller_package/muller_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Confirmação de presença pelo próprio cliente, perto da barbearia: alternativa ao QR Code, que continua igual.
///
/// A localização só é lida com o app aberto, em uma leitura por vez (nada de rastreamento contínuo), e só quando
/// há um agendamento que pode ser confirmado agora: aguardando, no dia e dentro da janela do horário. Chegar perto
/// não confirma nada sozinho: o app pergunta e quem confirma é o cliente, com um toque. A API confere de novo o
/// dono, o status, o dia, a janela e a distância (`POST /agendamentos/{id}/confirmar-presenca`).

/// Chave do pedido de precisão total no iOS (`NSLocationTemporaryUsageDescriptionDictionary` no Info.plist).
const String chavePrecisaoPresenca = 'ConfirmarPresenca';

const String presencaMensagemLonge =
    'Você ainda não está na barbearia. Ao chegar, tente de novo ou mostre o QR Code ao barbeiro.';
const String presencaMensagemSemPosicao =
    'Não foi possível obter sua localização agora. Mostre o QR Code ao barbeiro.';

/// O agendamento pode ser confirmado pela localização agora: aguardando, com a localização da barbearia, no dia
/// do serviço e de [PoliticaAgendamentoModel.presencaAntecedenciaMinutos] antes do horário até o fim da tolerância
/// de atraso. Mesma janela da API.
bool podeConfirmarPorPerto(
  AgendamentoModel item,
  DateTime agora,
  PoliticaAgendamentoModel politica,
) {
  final DateTime? inicio = item.dataHora;
  if (item.id == null ||
      !item.aguardando ||
      inicio == null ||
      item.latitude == null ||
      item.longitude == null) {
    return false;
  }
  final bool mesmoDia =
      inicio.year == agora.year &&
      inicio.month == agora.month &&
      inicio.day == agora.day;
  return mesmoDia &&
      !agora.isBefore(
        inicio.subtract(Duration(minutes: politica.presencaAntecedenciaMinutos)),
      ) &&
      !agora.isAfter(
        inicio.add(Duration(minutes: politica.toleranciaAtrasoMinutos)),
      );
}

/// Os agendamentos que podem ser confirmados pela localização agora.
List<AgendamentoModel> paraConfirmarPorPerto(
  Iterable<AgendamentoModel> itens,
  DateTime agora,
  PoliticaAgendamentoModel politica,
) {
  return itens
      .where((AgendamentoModel item) => podeConfirmarPorPerto(item, agora, politica))
      .toList();
}

/// Distância em metros entre dois pontos (haversine), a mesma conta da API.
double distanciaMetros(double lat1, double lng1, double lat2, double lng2) {
  const double raioTerra = 6371008.8;
  double rad(double graus) => graus * math.pi / 180;
  final double dLat = rad(lat2 - lat1);
  final double dLng = rad(lng2 - lng1);
  final double a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * raioTerra * math.asin(math.min(1, math.sqrt(a)));
}

/// Dos [candidatos], os que estão a até [raioMetros] da posição, do mais perto ao mais longe.
List<AgendamentoModel> pertoDaPosicao(
  Iterable<AgendamentoModel> candidatos,
  double latitude,
  double longitude,
  int raioMetros,
) {
  final List<(AgendamentoModel, double)> perto = <(AgendamentoModel, double)>[];
  for (final AgendamentoModel item in candidatos) {
    if (item.latitude == null || item.longitude == null) {
      continue;
    }
    final double d = distanciaMetros(latitude, longitude, item.latitude!, item.longitude!);
    if (d <= raioMetros) {
      perto.add((item, d));
    }
  }
  perto.sort(
    ((AgendamentoModel, double) a, (AgendamentoModel, double) b) => a.$2.compareTo(b.$2),
  );
  return perto.map(((AgendamentoModel, double) par) => par.$1).toList();
}

/// Situação da localização para confirmar a presença.
enum SituacaoLocalizacao {
  /// Permitida e precisa: dá para conferir.
  pronta,

  /// Ainda não pedida (ou negada uma vez): explicar e pedir.
  semPermissao,

  /// Negada de vez: só pelos ajustes do sistema.
  bloqueada,

  /// Permitida, mas aproximada (Android 12+ "aproximada", iOS sem "Localização Precisa").
  aproximada,

  /// Localização do aparelho desligada.
  desligada,
}

/// Acesso à localização do aparelho; nos testes, um falso.
abstract class FonteLocalizacao {
  Future<bool> servicoAtivo();
  Future<LocationPermission> permissao();
  Future<LocationPermission> pedirPermissao();
  Future<LocationAccuracyStatus> precisao();

  /// iOS: pede a precisão total só para esta vez (o sistema mostra o motivo do Info.plist).
  Future<LocationAccuracyStatus> pedirPrecisaoTotal();

  /// Uma leitura, com a melhor precisão, ou erro.
  Future<Position> posicaoAtual();
}

class _FonteGeolocator implements FonteLocalizacao {
  const _FonteGeolocator();

  @override
  Future<bool> servicoAtivo() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> permissao() => Geolocator.checkPermission();

  @override
  Future<LocationPermission> pedirPermissao() => Geolocator.requestPermission();

  @override
  Future<LocationAccuracyStatus> precisao() => Geolocator.getLocationAccuracy();

  @override
  Future<LocationAccuracyStatus> pedirPrecisaoTotal() =>
      Geolocator.requestTemporaryFullAccuracy(purposeKey: chavePrecisaoPresenca);

  @override
  Future<Position> posicaoAtual() => Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.best,
      timeLimit: Duration(seconds: 12),
    ),
  );
}

/// Envia a confirmação para a API; nos testes, um falso.
typedef EnviarConfirmacao =
    Future<AgendamentoModel> Function(int idAgendamento, Position posicao);

Future<AgendamentoModel> _enviarParaApi(int idAgendamento, Position posicao) async {
  final AppResponse response = await HttpCache.postHTTPCached(
    endpoint: AppEndpoints.endpointAgendamentoConfirmarPresenca(idAgendamento),
    body: <String, dynamic>{
      'latitude': posicao.latitude,
      'longitude': posicao.longitude,
      'precisao_metros': posicao.accuracy,
      'localizacao_simulada': posicao.isMocked,
    },
  );
  await HttpCache.invalidateContaining('agendamentos');
  return AgendamentoModel.fromJson(
    Map<String, dynamic>.from(jsonDecode(response.body) as Map),
  );
}

/// Resultado de uma conferência de proximidade.
class Chegada {
  const Chegada(this.agendamento, this.posicao);

  final AgendamentoModel agendamento;
  final Position posicao;
}

class PresencaPorPerto {
  PresencaPorPerto._({FonteLocalizacao? fonte, EnviarConfirmacao? enviar, bool? ios})
    : _fonte = fonte ?? const _FonteGeolocator(),
      _enviar = enviar ?? _enviarParaApi,
      _iosForcado = ios;

  static final PresencaPorPerto instance = PresencaPorPerto._();

  @visibleForTesting
  factory PresencaPorPerto.paraTeste({
    required FonteLocalizacao fonte,
    required EnviarConfirmacao enviar,
    bool ios = false,
  }) => PresencaPorPerto._(fonte: fonte, enviar: enviar, ios: ios);

  static const String _chaveExplicacao = 'presenca_localizacao_explicada';
  static const String _chaveDispensados = 'presenca_localizacao_dispensados';
  static const int _maxDispensados = 30;

  final FonteLocalizacao _fonte;
  final EnviarConfirmacao _enviar;
  final bool? _iosForcado;

  /// Ids dos agendamentos com o cliente perto da barbearia na última conferência (o card mostra o aviso).
  final ValueNotifier<Set<int>> pertos = ValueNotifier<Set<int>>(<int>{});

  bool get _ios => _iosForcado ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  /// Como está a localização agora, sem pedir nada ao usuário.
  Future<SituacaoLocalizacao> situacao() async {
    try {
      if (!await _fonte.servicoAtivo()) {
        return SituacaoLocalizacao.desligada;
      }
      switch (await _fonte.permissao()) {
        case LocationPermission.denied:
        case LocationPermission.unableToDetermine:
          return SituacaoLocalizacao.semPermissao;
        case LocationPermission.deniedForever:
          return SituacaoLocalizacao.bloqueada;
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }
      return await _fonte.precisao() == LocationAccuracyStatus.reduced
          ? SituacaoLocalizacao.aproximada
          : SituacaoLocalizacao.pronta;
    } catch (_) {
      return SituacaoLocalizacao.semPermissao;
    }
  }

  /// Pede a permissão do sistema (depois da explicação no app) e, no iOS com localização aproximada, a precisão
  /// total para esta vez. Só "enquanto o app está em uso": nada em segundo plano.
  Future<SituacaoLocalizacao> pedirPermissao() async {
    try {
      final SituacaoLocalizacao atual = await situacao();
      if (atual == SituacaoLocalizacao.semPermissao) {
        await _fonte.pedirPermissao();
      }
      final SituacaoLocalizacao depois = await situacao();
      if (depois == SituacaoLocalizacao.aproximada && _ios) {
        return await _fonte.pedirPrecisaoTotal() == LocationAccuracyStatus.precise
            ? SituacaoLocalizacao.pronta
            : SituacaoLocalizacao.aproximada;
      }
      return depois;
    } catch (_) {
      return situacao();
    }
  }

  /// Uma leitura da posição, ou null se não deu (sem sinal, tempo esgotado).
  Future<Position?> posicao() async {
    try {
      return await _fonte.posicaoAtual();
    } catch (_) {
      return null;
    }
  }

  /// Confere se o cliente está perto da barbearia de algum agendamento que pode ser confirmado agora. Lê a
  /// localização só se houver um e a permissão já estiver dada (não pede nada). Atualiza [pertos].
  Future<Chegada?> procurar(
    Iterable<AgendamentoModel> itens,
    PoliticaAgendamentoModel politica, {
    DateTime? agora,
  }) async {
    final List<AgendamentoModel> candidatos = paraConfirmarPorPerto(
      itens,
      agora ?? DateTime.now(),
      politica,
    );
    if (candidatos.isEmpty || await situacao() != SituacaoLocalizacao.pronta) {
      _marcarPertos(const <int>{});
      return null;
    }
    final Position? lida = await posicao();
    if (lida == null) {
      return null;
    }
    final List<AgendamentoModel> perto = lida.accuracy > politica.presencaPrecisaoMaximaMetros
        ? const <AgendamentoModel>[]
        : pertoDaPosicao(candidatos, lida.latitude, lida.longitude, politica.presencaRaioMetros);
    _marcarPertos(perto.map((AgendamentoModel item) => item.id!).toSet());
    return perto.isEmpty ? null : Chegada(perto.first, lida);
  }

  /// Envia a confirmação. Erros da API (fora do raio, já confirmado, fora do horário) sobem para quem chamou.
  Future<AgendamentoModel> confirmar(AgendamentoModel agendamento, Position posicao) async {
    final AgendamentoModel confirmado = await _enviar(agendamento.id!, posicao);
    _marcarPertos(
      pertos.value.where((int id) => id != agendamento.id).toSet(),
    );
    return confirmado;
  }

  void _marcarPertos(Set<int> ids) {
    if (!setEquals(ids, pertos.value)) {
      pertos.value = ids;
    }
  }

  /// A explicação ("Confirme sua presença automaticamente!") já foi mostrada uma vez.
  Future<bool> explicacaoVista() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_chaveExplicacao) ?? false;
  }

  Future<void> marcarExplicacaoVista() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chaveExplicacao, true);
  }

  /// "Agora não" no aviso de chegada: o aviso não volta para este agendamento (o botão no card continua).
  Future<bool> dispensado(int idAgendamento) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_chaveDispensados) ?? const <String>[]).contains('$idAgendamento');
  }

  Future<void> dispensar(int idAgendamento) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> ids = <String>[
      ...(prefs.getStringList(_chaveDispensados) ?? const <String>[]).where(
        (String id) => id != '$idAgendamento',
      ),
      '$idAgendamento',
    ];
    await prefs.setStringList(
      _chaveDispensados,
      ids.length > _maxDispensados ? ids.sublist(ids.length - _maxDispensados) : ids,
    );
  }
}
