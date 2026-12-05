import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/ordem_servico_model.dart';
import 'package:app_razor/pages/pagamento/escolher_forma_pagamento.dart';
import 'package:app_razor/pages/pagamento/pagamento_modal.dart';
import 'package:app_razor/pages/pagamento/pagar_ordem_servico.dart';
import 'package:flutter/material.dart';

/// Abre direto o pagamento da reserva recém-criada, na [forma] já escolhida.
/// Um serviço só paga a cobrança dele; a ordem paga tudo numa só.
Future<bool> pagarReserva({
  required BuildContext context,
  required List<AgendamentoModel> agendamentos,
  required FormaPagamento forma,
}) {
  final String? idOrdem = agendamentos.first.idOrdemServico;
  if (agendamentos.length == 1 || idOrdem == null) {
    return showPagamentoModal(
      context: context,
      agendamento: agendamentos.first,
      forma: forma,
    );
  }
  return pagarOrdemServico(
    context: context,
    ordem: OrdemServicoGrupo(id: idOrdem, itens: agendamentos),
    forma: forma,
  );
}
