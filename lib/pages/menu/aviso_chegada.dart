import 'dart:async';
import 'dart:convert';

import 'package:app_razor/functions/presenca_localizacao.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/politica_agendamento_model.dart';
import 'package:app_razor/pages/agendamentos/agendamentos_service.dart';
import 'package:app_razor/pages/agendamentos/widgets/presenca_modal.dart';
import 'package:flutter/widgets.dart';
import 'package:muller_package/muller_package.dart';

/// "Você chegou à barbearia?" com o app aberto: confere ao abrir, ao voltar para o app e, enquanto houver um
/// agendamento na janela de confirmação, a cada [intervalo]. Sem agendamento na janela, não lê a localização.
///
/// Uma pergunta por agendamento: "Agora não" não volta a perguntar (o botão no card continua). A explicação
/// da localização aparece uma vez, na primeira vez em que há um agendamento na janela e a permissão não foi
/// pedida.
class AvisoChegada with WidgetsBindingObserver {
  AvisoChegada({required BuildContext? Function() contexto}) : _contexto = contexto;

  static const Duration intervalo = Duration(minutes: 2);

  final BuildContext? Function() _contexto;
  final Set<int> _perguntados = <int>{};
  Timer? _timer;
  bool _conferindo = false;
  bool _temCandidato = false;
  bool _ativo = false;

  void iniciar() {
    if (_ativo) {
      return;
    }
    _ativo = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(intervalo, (_) {
      if (_temCandidato) {
        unawaited(conferir());
      }
    });
    unawaited(conferir());
  }

  void parar() {
    if (!_ativo) {
      return;
    }
    _ativo = false;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
    PresencaPorPerto.instance.pertos.value = <int>{};
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(conferir());
    }
  }

  Future<void> conferir() async {
    if (_conferindo || !_ativo) {
      return;
    }
    _conferindo = true;
    try {
      await _conferir();
    } catch (_) {
      // Sem rede ou sem localização: tenta de novo na próxima vez.
    } finally {
      _conferindo = false;
    }
  }

  Future<void> _conferir() async {
    final PresencaPorPerto presenca = PresencaPorPerto.instance;
    final List<AgendamentoModel>? itens = await _carregar(forceRefresh: false);
    if (itens == null) {
      return;
    }
    final PoliticaAgendamentoModel politica = await getPoliticaAgendamento();
    _temCandidato = paraConfirmarPorPerto(itens, DateTime.now(), politica).isNotEmpty;
    if (!_temCandidato) {
      presenca.pertos.value = <int>{};
      return;
    }

    // Primeira vez com um horário para confirmar e a localização nunca pedida: explica e pede (uma vez só).
    if (await presenca.situacao() == SituacaoLocalizacao.semPermissao &&
        !await presenca.explicacaoVista()) {
      final BuildContext? contexto = _contexto();
      if (contexto == null || !contexto.mounted) {
        return;
      }
      await garantirLocalizacao(contexto);
    }

    final Chegada? chegada = await presenca.procurar(itens, politica);
    final int? id = chegada?.agendamento.id;
    if (chegada == null || id == null || _perguntados.contains(id) || await presenca.dispensado(id)) {
      return;
    }

    // Antes de perguntar, a situação atual na API (pode ter sido confirmado pelo QR agora há pouco).
    final List<AgendamentoModel>? atuais = await _carregar(forceRefresh: true);
    AgendamentoModel? atual;
    for (final AgendamentoModel item in atuais ?? const <AgendamentoModel>[]) {
      if (item.id == id) {
        atual = item;
      }
    }
    if (atual == null || !podeConfirmarPorPerto(atual, DateTime.now(), politica)) {
      return;
    }

    final BuildContext? contexto = _contexto();
    if (contexto == null || !contexto.mounted) {
      return;
    }
    _perguntados.add(id);
    final bool confirmar = await showChegouNaBarbeariaModal(contexto, atual);
    if (!confirmar) {
      await presenca.dispensar(id);
      return;
    }
    if (contexto.mounted) {
      await enviarPresenca(contexto, Chegada(atual, chegada.posicao));
    }
  }

  static Future<List<AgendamentoModel>?> _carregar({required bool forceRefresh}) async {
    try {
      final AppResponse response = await getAgendamentos(forceRefresh: forceRefresh);
      final dynamic json = jsonDecode(response.body);
      final dynamic itens = json is Map ? json['itens'] : null;
      if (itens is! List) {
        return null;
      }
      return itens
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                AgendamentoModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    } catch (_) {
      return null;
    }
  }
}
