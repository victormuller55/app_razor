import 'package:app_razor/models/ordem_servico_model.dart';
import 'package:app_razor/pages/pagamento/escolher_forma_pagamento.dart';
import 'package:app_razor/pages/pagamento/pagamento_modal.dart';
import 'package:flutter/material.dart';

/// Paga a ordem de serviço com uma cobrança só, somando os serviços em aberto.
/// Devolve true se a API confirmou o pagamento.
Future<bool> pagarOrdemServico({
  required BuildContext context,
  required OrdemServicoGrupo ordem,
  FormaPagamento? forma,
}) async {
  final int? idOrdem = ordem.idApi;
  if (idOrdem == null || ordem.aPagar.isEmpty) {
    return false;
  }

  return showPagamentoOrdemModal(
    context: context,
    idOrdem: idOrdem,
    servicos: ordem.aPagar.length,
    valorPrevisto: ordem.totalAPagar,
    forma: forma,
  );
}
