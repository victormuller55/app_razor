import 'package:app_razor/functions/presenca_localizacao.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/politica_agendamento_model.dart';
import 'package:app_razor/pages/agendamentos/widgets/chegada_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double _lat = -23.5614;
const double _lng = -46.6559;
const PoliticaAgendamentoModel _politica = PoliticaAgendamentoModel();

AgendamentoModel _agendamento({
  int id = 1,
  String status = 'AGENDADO',
  DateTime? inicio,
  double? lat = _lat,
  double? lng = _lng,
  String? meio,
}) {
  final DateTime h = inicio ?? DateTime(2026, 12, 5, 15, 0);
  String dois(int v) => v.toString().padLeft(2, '0');
  return AgendamentoModel.fromJson(<String, dynamic>{
    'id': id,
    'status': status,
    'data_agendamento': '${h.year}-${dois(h.month)}-${dois(h.day)}',
    'hora_inicio': '${dois(h.hour)}:${dois(h.minute)}:00',
    'hora_fim': '${dois(h.hour)}:${dois(h.minute + 30 > 59 ? 59 : h.minute + 30)}:00',
    'latitude': lat,
    'longitude': lng,
    'nome_barbearia': 'Navalha Prime',
    'meio_confirmacao_presenca': meio,
  });
}

Position _posicao(double lat, double lng, {double precisao = 10, bool simulada = false}) {
  return Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime(2026, 12, 5, 14, 50),
    accuracy: precisao,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
    isMocked: simulada,
  );
}

class _FonteFalsa implements FonteLocalizacao {
  bool ativo = true;
  LocationPermission permissaoAtual = LocationPermission.whileInUse;
  LocationPermission depoisDoPedido = LocationPermission.whileInUse;
  LocationAccuracyStatus precisaoAtual = LocationAccuracyStatus.precise;
  LocationAccuracyStatus depoisDaPrecisaoTotal = LocationAccuracyStatus.precise;
  Position? posicao = _posicao(_lat, _lng);
  int pedidosPermissao = 0;
  int pedidosPrecisao = 0;
  int leituras = 0;

  @override
  Future<bool> servicoAtivo() async => ativo;

  @override
  Future<LocationPermission> permissao() async => permissaoAtual;

  @override
  Future<LocationPermission> pedirPermissao() async {
    pedidosPermissao++;
    permissaoAtual = depoisDoPedido;
    return permissaoAtual;
  }

  @override
  Future<LocationAccuracyStatus> precisao() async => precisaoAtual;

  @override
  Future<LocationAccuracyStatus> pedirPrecisaoTotal() async {
    pedidosPrecisao++;
    precisaoAtual = depoisDaPrecisaoTotal;
    return precisaoAtual;
  }

  @override
  Future<Position> posicaoAtual() async {
    leituras++;
    final Position? p = posicao;
    if (p == null) {
      throw Exception('sem sinal');
    }
    return p;
  }
}

void main() {
  final DateTime agora = DateTime(2026, 12, 5, 14, 50);

  group('janela de confirmação pela localização', () {
    test('abre 60 min antes e fecha no fim da tolerância de atraso', () {
      final AgendamentoModel ag = _agendamento(inicio: DateTime(2026, 12, 5, 15, 0));
      expect(podeConfirmarPorPerto(ag, DateTime(2026, 12, 5, 13, 59), _politica), isFalse);
      expect(podeConfirmarPorPerto(ag, DateTime(2026, 12, 5, 14, 0), _politica), isTrue);
      expect(podeConfirmarPorPerto(ag, DateTime(2026, 12, 5, 15, 15), _politica), isTrue);
      expect(podeConfirmarPorPerto(ag, DateTime(2026, 12, 5, 15, 16), _politica), isFalse);
    });

    test('só aguardando, no dia e com a localização da barbearia', () {
      expect(podeConfirmarPorPerto(_agendamento(status: 'CONFIRMADO'), agora, _politica), isFalse);
      expect(podeConfirmarPorPerto(_agendamento(status: 'CANCELADO'), agora, _politica), isFalse);
      expect(podeConfirmarPorPerto(_agendamento(lat: null, lng: null), agora, _politica), isFalse);
      expect(
        podeConfirmarPorPerto(_agendamento(inicio: DateTime(2026, 12, 6, 0, 30)), DateTime(2026, 12, 5, 23, 50), _politica),
        isFalse,
      );
    });

    test('valores da API mudam a janela e o raio', () {
      final PoliticaAgendamentoModel politica = PoliticaAgendamentoModel.fromJson(<String, dynamic>{
        'presenca_raio_metros': 250,
        'presenca_precisao_maxima_metros': 80,
        'presenca_antecedencia_minutos': 30,
      });
      expect(politica.presencaRaioMetros, 250);
      expect(politica.presencaPrecisaoMaximaMetros, 80);
      expect(podeConfirmarPorPerto(_agendamento(), DateTime(2026, 12, 5, 14, 20), politica), isFalse);
      expect(podeConfirmarPorPerto(_agendamento(), DateTime(2026, 12, 5, 14, 30), politica), isTrue);
    });
  });

  test('distância e quem está dentro do raio, do mais perto ao mais longe', () {
    expect(distanciaMetros(_lat, _lng, _lat + 0.00045, _lng), closeTo(50, 1));
    final List<AgendamentoModel> perto = pertoDaPosicao(
      <AgendamentoModel>[
        _agendamento(id: 1, lat: _lat + 0.0008), // ~89 m
        _agendamento(id: 2), // 0 m
        _agendamento(id: 3, lat: _lat + 0.002), // ~222 m
      ],
      _lat,
      _lng,
      100,
    );
    expect(perto.map((AgendamentoModel a) => a.id), <int>[2, 1]);
  });

  test('texto da chegada no card', () {
    expect(textoChegada(_agendamento(), naJanela: true, perto: false), 'Aguardando chegada');
    expect(
      textoChegada(_agendamento(), naJanela: true, perto: true),
      'Você está próximo da barbearia. Confirme sua presença.',
    );
    expect(textoChegada(_agendamento(), naJanela: false, perto: false), isNull);
    expect(
      textoChegada(_agendamento(status: 'CONFIRMADO', meio: 'LOCALIZACAO'), naJanela: false, perto: false),
      'Presença confirmada por você',
    );
    expect(
      textoChegada(_agendamento(status: 'CONFIRMADO', meio: 'QR'), naJanela: false, perto: false),
      'Presença confirmada via QR Code',
    );
    expect(_agendamento(meio: 'QR').meioConfirmacaoPresenca, 'QR');
  });

  group('PresencaPorPerto', () {
    late _FonteFalsa fonte;
    late List<int> enviados;
    late PresencaPorPerto presenca;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      fonte = _FonteFalsa();
      enviados = <int>[];
      presenca = PresencaPorPerto.paraTeste(
        fonte: fonte,
        enviar: (int id, Position p) async {
          enviados.add(id);
          return _agendamento(id: id, status: 'CONFIRMADO', meio: 'LOCALIZACAO');
        },
      );
    });

    test('situação: precisa, aproximada, negada, bloqueada e desligada', () async {
      expect(await presenca.situacao(), SituacaoLocalizacao.pronta);
      fonte.precisaoAtual = LocationAccuracyStatus.reduced;
      expect(await presenca.situacao(), SituacaoLocalizacao.aproximada);
      fonte.permissaoAtual = LocationPermission.denied;
      expect(await presenca.situacao(), SituacaoLocalizacao.semPermissao);
      fonte.permissaoAtual = LocationPermission.deniedForever;
      expect(await presenca.situacao(), SituacaoLocalizacao.bloqueada);
      fonte.ativo = false;
      expect(await presenca.situacao(), SituacaoLocalizacao.desligada);
    });

    test('pedido: só enquanto em uso; no iOS aproximado pede a precisão total', () async {
      fonte.permissaoAtual = LocationPermission.denied;
      expect(await presenca.pedirPermissao(), SituacaoLocalizacao.pronta);
      expect(fonte.pedidosPermissao, 1);

      final _FonteFalsa ios = _FonteFalsa()
        ..permissaoAtual = LocationPermission.denied
        ..precisaoAtual = LocationAccuracyStatus.reduced;
      final PresencaPorPerto noIos = PresencaPorPerto.paraTeste(
        fonte: ios,
        enviar: (int id, Position p) async => _agendamento(),
        ios: true,
      );
      expect(await noIos.pedirPermissao(), SituacaoLocalizacao.pronta);
      expect(ios.pedidosPrecisao, 1);

      // Negou: continua sem, e o app segue com o QR Code.
      final _FonteFalsa negou = _FonteFalsa()
        ..permissaoAtual = LocationPermission.denied
        ..depoisDoPedido = LocationPermission.denied;
      final PresencaPorPerto semLocal = PresencaPorPerto.paraTeste(
        fonte: negou,
        enviar: (int id, Position p) async => _agendamento(),
      );
      expect(await semLocal.pedirPermissao(), SituacaoLocalizacao.semPermissao);
    });

    test('sem agendamento na janela não lê a localização', () async {
      final Chegada? chegada = await presenca.procurar(
        <AgendamentoModel>[_agendamento(inicio: DateTime(2026, 12, 5, 19, 0))],
        _politica,
        agora: agora,
      );
      expect(chegada, isNull);
      expect(fonte.leituras, 0);
    });

    test('sem permissão ou aproximada: não lê nem pede nada', () async {
      fonte.permissaoAtual = LocationPermission.denied;
      expect(await presenca.procurar(<AgendamentoModel>[_agendamento()], _politica, agora: agora), isNull);
      fonte.permissaoAtual = LocationPermission.whileInUse;
      fonte.precisaoAtual = LocationAccuracyStatus.reduced;
      expect(await presenca.procurar(<AgendamentoModel>[_agendamento()], _politica, agora: agora), isNull);
      expect(fonte.leituras, 0);
      expect(fonte.pedidosPermissao, 0);
    });

    test('dentro do raio: acha o agendamento e marca no card', () async {
      fonte.posicao = _posicao(_lat + 0.00045, _lng);
      final Chegada? chegada = await presenca.procurar(
        <AgendamentoModel>[_agendamento(id: 7), _agendamento(id: 8, lat: _lat + 0.01)],
        _politica,
        agora: agora,
      );
      expect(chegada?.agendamento.id, 7);
      expect(presenca.pertos.value, <int>{7});
      expect(fonte.leituras, 1);
    });

    test('fora do raio, posição imprecisa ou sem sinal: nada', () async {
      fonte.posicao = _posicao(_lat + 0.002, _lng);
      expect(await presenca.procurar(<AgendamentoModel>[_agendamento()], _politica, agora: agora), isNull);
      expect(presenca.pertos.value, isEmpty);
      fonte.posicao = _posicao(_lat, _lng, precisao: 500);
      expect(await presenca.procurar(<AgendamentoModel>[_agendamento()], _politica, agora: agora), isNull);
      fonte.posicao = null;
      expect(await presenca.procurar(<AgendamentoModel>[_agendamento()], _politica, agora: agora), isNull);
    });

    test('confirmar envia e tira o aviso de perto', () async {
      fonte.posicao = _posicao(_lat, _lng);
      final Chegada chegada = (await presenca.procurar(
        <AgendamentoModel>[_agendamento(id: 9)],
        _politica,
        agora: agora,
      ))!;
      final AgendamentoModel confirmado = await presenca.confirmar(chegada.agendamento, chegada.posicao);
      expect(enviados, <int>[9]);
      expect(confirmado.confirmado, isTrue);
      expect(presenca.pertos.value, isEmpty);
    });

    test('"Agora não" e a explicação ficam guardados', () async {
      expect(await presenca.dispensado(5), isFalse);
      await presenca.dispensar(5);
      expect(await presenca.dispensado(5), isTrue);
      expect(await presenca.dispensado(6), isFalse);
      expect(await presenca.explicacaoVista(), isFalse);
      await presenca.marcarExplicacaoVista();
      expect(await presenca.explicacaoVista(), isTrue);
    });
  });
}
