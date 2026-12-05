import 'dart:async';
import 'dart:convert';

import 'package:app_razor/functions/api_error.dart';
import 'package:app_razor/models/pagamento_model.dart';
import 'package:app_razor/pages/pagamento/pagamento_event.dart';
import 'package:app_razor/pages/pagamento/pagamento_service.dart';
import 'package:app_razor/pages/pagamento/pagamento_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:muller_package/muller_package.dart';

typedef ChamadaPagamento =
    Future<AppResponse> Function({required int idAgendamento});
typedef ChamadaSimulacao = Future<AppResponse> Function({required int idPagamento});

/// Pix de um agendamento: gera o QR Code pela API e só mostra "pago" quando a API confirmar com o
/// Mercado Pago. Enquanto o Pix está na tela, confere o status de tempos em tempos.
/// Toques repetidos enquanto algo está em andamento são ignorados.
class PagamentoBloc extends Bloc<PagamentoEvent, PagamentoState> {
  PagamentoBloc({
    required this.idAgendamento,
    ChamadaPagamento? iniciar,
    ChamadaPagamento? consultar,
    ChamadaSimulacao? simular,
    this.intervaloConsulta = const Duration(seconds: 5),
  }) : _iniciar = iniciar ?? iniciarPagamento,
       _consultar = consultar ?? consultarPagamento,
       _simular = simular ?? simularPagamento,
       super(PagamentoState.inicio()) {
    on<PagamentoIniciarEvent>(_iniciarPagamento);
    on<PagamentoRetornouEvent>(_consultarAgora);
    on<PagamentoConsultarEvent>(_consultarAgora);
    on<PagamentoAutenticadoEvent>(_aoAutenticar);
    on<PagamentoSimularEvent>(_simularPagamento);
  }

  final int idAgendamento;
  final ChamadaPagamento _iniciar;
  final ChamadaPagamento _consultar;
  final ChamadaSimulacao _simular;

  /// De quanto em quanto tempo confere o Pix aberto (a API limita as consultas ao provedor).
  final Duration intervaloConsulta;
  bool _ocupado = false;

  /// Desafio do banco da cobrança atual (a consulta não traz de novo).
  DesafioPagamento? desafio;

  /// Conferências que ainda restam depois da autenticação: o resultado pode demorar a chegar.
  int _conferenciasBanco = 0;
  bool _autenticou = false;
  static const int _maxConferenciasBanco = 12;
  DateTime? _ultimoInicio;
  Timer? _timer;
  static const Duration _intervaloMinimoInicio = Duration(seconds: 1);

  Future<void> _iniciarPagamento(
    PagamentoIniciarEvent event,
    Emitter<PagamentoState> emit,
  ) async {
    final DateTime agora = DateTime.now();
    final bool toqueRepetido =
        _ultimoInicio != null && agora.difference(_ultimoInicio!) < _intervaloMinimoInicio;
    if (_ocupado || toqueRepetido || state.etapa == EtapaPagamento.aprovado) {
      return;
    }
    _ultimoInicio = agora;
    _ocupado = true;
    emit(state.copiar(etapa: EtapaPagamento.preparando));

    try {
      emit(_estadoDe(_ler(await _iniciar(idAgendamento: idAgendamento))));
    } catch (e) {
      emit(_estadoDeErro(e));
    } finally {
      _ocupado = false;
      _acompanhar();
    }
  }

  /// Confere com a API. Falha de rede durante o Pix aberto não tira o QR Code da tela.
  Future<void> _consultarAgora(
    PagamentoEvent event,
    Emitter<PagamentoState> emit,
  ) async {
    if (_ocupado || state.pagamento == null || state.etapa == EtapaPagamento.aprovado) {
      return;
    }
    _ocupado = true;
    final bool pixNaTela = state.etapa == EtapaPagamento.aguardandoPix;
    final bool esperandoBanco = _conferenciasBanco > 0;
    if (esperandoBanco) {
      _conferenciasBanco--;
    }
    if (!pixNaTela) {
      emit(state.copiar(etapa: EtapaPagamento.verificando));
    }

    try {
      emit(_estadoDe(_ler(await _consultar(idAgendamento: idAgendamento))));
    } catch (e) {
      // Falha de rede enquanto espera o banco: tenta na próxima conferência.
      if (!pixNaTela && !(esperandoBanco && _conferenciasBanco > 0)) {
        emit(_estadoDeErro(e));
      }
    } finally {
      _ocupado = false;
      _acompanhar();
    }
  }

  Future<void> _aoAutenticar(
    PagamentoAutenticadoEvent event,
    Emitter<PagamentoState> emit,
  ) async {
    _autenticou = true;
    _conferenciasBanco = _maxConferenciasBanco;
    await _consultarAgora(event, emit);
  }

  /// Pix de teste: a API aprova como se o cliente tivesse pago e o estado vem da consulta de sempre.
  Future<void> _simularPagamento(
    PagamentoSimularEvent event,
    Emitter<PagamentoState> emit,
  ) async {
    final int? idPagamento = state.pagamento?.id;
    if (_ocupado || idPagamento == null || state.etapa != EtapaPagamento.aguardandoPix) {
      return;
    }
    _ocupado = true;
    emit(state.copiar(etapa: EtapaPagamento.verificando));

    try {
      await _simular(idPagamento: idPagamento);
      emit(_estadoDe(_ler(await _consultar(idAgendamento: idAgendamento))));
    } catch (e) {
      emit(_estadoDeErro(e));
    } finally {
      _ocupado = false;
      _acompanhar();
    }
  }

  /// Enquanto o Pix estiver aberto (ou o banco não responder), agenda a próxima conferência.
  void _acompanhar() {
    _timer?.cancel();
    final bool esperaBanco =
        state.etapa == EtapaPagamento.verificando && _conferenciasBanco > 0;
    if (isClosed ||
        (state.etapa != EtapaPagamento.aguardandoPix && !esperaBanco)) {
      return;
    }
    _timer = Timer(intervaloConsulta, () {
      if (!isClosed) {
        add(PagamentoConsultarEvent());
      }
    });
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }

  PagamentoModel _ler(AppResponse response) {
    return PagamentoModel.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  PagamentoState _estadoDe(PagamentoModel pagamento) {
    desafio = pagamento.desafio ?? desafio;
    final EtapaPagamento etapa = switch (pagamento.status) {
      StatusPagamento.aprovado => EtapaPagamento.aprovado,
      StatusPagamento.processando => EtapaPagamento.processando,
      StatusPagamento.pendente =>
        pagamento.esperaBanco && _conferenciasBanco > 0
            ? EtapaPagamento.verificando
            : pagamento.esperaBanco && _autenticou
            ? EtapaPagamento.processando
            : pagamento.esperaBanco
            ? EtapaPagamento.autenticacao
            : pagamento.cartao
            ? EtapaPagamento.processando
            : pagamento.pixCopiaCola == null
            ? EtapaPagamento.expirado
            : EtapaPagamento.aguardandoPix,
      StatusPagamento.recusado => EtapaPagamento.recusado,
      StatusPagamento.expirado => EtapaPagamento.expirado,
      StatusPagamento.cancelado => EtapaPagamento.cancelado,
      StatusPagamento.reembolsado ||
      StatusPagamento.reembolsoParcial => EtapaPagamento.reembolsado,
      _ => EtapaPagamento.erro,
    };
    return PagamentoState(etapa: etapa, pagamento: pagamento);
  }

  /// Sem rede é falta de conexão. Tempo esgotado e erro da API mostram a mensagem segura
  /// (no timeout, ela manda conferir antes de gerar outro Pix). O carregamento já foi encerrado.
  PagamentoState _estadoDeErro(Object e) {
    final ErrorModel erro = errorModelFromApi(e);
    return state.copiar(
      etapa: erro.tipo == tipoSemConexao ? EtapaPagamento.erroConexao : EtapaPagamento.erro,
      mensagem: erro.mensagem,
    );
  }
}
