import 'dart:convert';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/pages/pagamento/pagamento_service.dart';
import 'package:app_razor/widgets/app_folha_modal.dart';
import 'package:app_razor/widgets/app_header_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

/// [naBarbearia] não gera cobrança: só existe na escolha da tela de agendamento.
enum FormaPagamento { pix, cartaoCredito, cartaoDebito, naBarbearia }

/// Pergunta Pix ou cartão. Sem cartão na API (ou se a consulta falhar), segue direto com o Pix.
/// Devolve null se o cliente fechar a folha.
Future<FormaPagamento?> escolherFormaPagamento({
  required BuildContext context,
  Future<AppResponse> Function() consultar = consultarOpcoesPagamento,
}) async {
  bool credito = false;
  bool debito = false;
  try {
    final dynamic json = jsonDecode((await consultar()).body);
    credito = json is Map<String, dynamic> && json['cartao_credito'] == true;
    debito = json is Map<String, dynamic> && json['cartao_debito'] == true;
  } catch (_) {}

  if (!context.mounted) {
    return null;
  }
  if (!credito && !debito) {
    return FormaPagamento.pix;
  }
  return showModalBottomSheet<FormaPagamento>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext modalContext) => FolhaModal(
      titulo: 'Como você quer pagar?',
      icone: Phosphor.wallet,
      conteudo: <Widget>[
        _Opcao(
          icone: Phosphor.pixLogo,
          titulo: 'Pix',
          descricao: 'Copie o código e pague no app do banco',
          onTap: () => Navigator.of(modalContext).pop(FormaPagamento.pix),
        ),
        if (credito)
          _Opcao(
            icone: Phosphor.creditCard,
            titulo: 'Cartão de crédito',
            descricao: 'À vista, com os dados protegidos pelo Mercado Pago',
            onTap: () =>
                Navigator.of(modalContext).pop(FormaPagamento.cartaoCredito),
          ),
        if (debito)
          _Opcao(
            icone: Phosphor.cardholder,
            titulo: 'Cartão de débito',
            descricao: 'Você confirma no seu banco',
            onTap: () =>
                Navigator.of(modalContext).pop(FormaPagamento.cartaoDebito),
          ),
      ],
    ),
  );
}

class _Opcao extends StatelessWidget {
  const _Opcao({
    required this.icone,
    required this.titulo,
    required this.descricao,
    required this.onTap,
  });

  final IconData icone;
  final String titulo;
  final String descricao;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius raio = BorderRadius.circular(16);

    return Material(
      color: AppEstilo.campoFundo,
      borderRadius: raio,
      child: InkWell(
        borderRadius: raio,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: <Widget>[
              Icon(icone, size: 26, color: local.AppColors.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      titulo,
                      style: TextStyle(
                        fontFamily: AppFonts.titulo,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: local.AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      descricao,
                      style: TextStyle(
                        fontFamily: AppFonts.family,
                        fontSize: 13,
                        color: local.AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Phosphor.caretRight,
                size: 18,
                color: local.AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
