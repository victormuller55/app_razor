/// Pagamento de um agendamento pelo app. O status vem sempre da API, que confirma com o
/// Mercado Pago: abrir o QR Code ou voltar para o app nunca decide se foi pago.
enum StatusPagamento {
  pendente('PENDENTE'),
  processando('PROCESSANDO'),
  aprovado('APROVADO'),
  recusado('RECUSADO'),
  cancelado('CANCELADO'),
  expirado('EXPIRADO'),
  reembolsado('REEMBOLSADO'),
  reembolsoParcial('REEMBOLSO_PARCIAL'),
  contestado('CONTESTADO'),
  desconhecido('');

  const StatusPagamento(this.valor);

  final String valor;

  static StatusPagamento from(String? valor) {
    for (final StatusPagamento status in values) {
      if (status.valor == valor && status != desconhecido) {
        return status;
      }
    }
    return desconhecido;
  }
}

/// Autenticação que o banco do cliente pediu para o débito.
class DesafioPagamento {
  const DesafioPagamento({required this.url, required this.creq});

  final String url;
  final String creq;

  static DesafioPagamento? fromJson(dynamic json) {
    if (json is! Map || json['url'] is! String || json['creq'] is! String) {
      return null;
    }
    return DesafioPagamento(url: json['url'] as String, creq: json['creq'] as String);
  }
}

class PagamentoModel {
  int? id;
  int? idAgendamento;
  StatusPagamento status;
  String? statusDetalhe;
  double? valorTotal;
  String? metodoPagamento;
  String? tipoPagamento;

  /// Código Pix copia e cola (o QR Code é gerado a partir dele); só vem enquanto está pendente.
  String? pixCopiaCola;
  DateTime? expiraEm;

  /// Quando a API confirmou o pagamento.
  DateTime? dataConfirmacao;

  /// Só vem na resposta da cobrança; a API não guarda.
  DesafioPagamento? desafio;

  PagamentoModel({
    this.id,
    this.idAgendamento,
    this.status = StatusPagamento.desconhecido,
    this.statusDetalhe,
    this.valorTotal,
    this.metodoPagamento,
    this.tipoPagamento,
    this.pixCopiaCola,
    this.expiraEm,
    this.dataConfirmacao,
    this.desafio,
  });

  factory PagamentoModel.fromJson(Map<String, dynamic> json) {
    final dynamic valor = json['valor_total'];
    final String? pix = json['pix_copia_cola']?.toString();
    return PagamentoModel(
      id: json['id'] is num ? (json['id'] as num).toInt() : null,
      idAgendamento: json['id_agendamento'] is num
          ? (json['id_agendamento'] as num).toInt()
          : null,
      status: StatusPagamento.from(json['status']?.toString()),
      statusDetalhe: json['status_detalhe']?.toString(),
      valorTotal: valor is num ? valor.toDouble() : double.tryParse('$valor'),
      metodoPagamento: json['metodo_pagamento']?.toString(),
      tipoPagamento: json['tipo_pagamento']?.toString(),
      pixCopiaCola: pix == null || pix.isEmpty ? null : pix,
      expiraEm: DateTime.tryParse(json['expira_em']?.toString() ?? ''),
      dataConfirmacao: DateTime.tryParse(json['data_confirmacao']?.toString() ?? ''),
      desafio: DesafioPagamento.fromJson(json['desafio']),
    );
  }

  /// Débito esperando o cliente autenticar no banco.
  bool get esperaBanco =>
      status == StatusPagamento.pendente && cartao && statusDetalhe == 'pending_challenge';

  bool get cartao => tipoPagamento?.endsWith('_card') ?? false;

  bool get aprovado => status == StatusPagamento.aprovado;

  /// Ainda pode virar aprovado: vale continuar consultando.
  bool get emAberto =>
      status == StatusPagamento.pendente || status == StatusPagamento.processando;
}
