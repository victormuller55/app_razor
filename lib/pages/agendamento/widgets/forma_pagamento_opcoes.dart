import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/app_config/const/app_radius.dart';
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/pages/pagamento/escolher_forma_pagamento.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

/// Formas de pagamento para escolher na própria tela de agendamento.
class FormaPagamentoOpcoes extends StatelessWidget {
  const FormaPagamentoOpcoes({
    super.key,
    required this.credito,
    required this.debito,
    required this.selecionada,
    required this.onSelecionar,
  });

  final bool credito;
  final bool debito;
  final FormaPagamento? selecionada;
  final ValueChanged<FormaPagamento> onSelecionar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        _opcao(
          FormaPagamento.pix,
          Phosphor.pixLogo,
          'Pix',
          'Pague agora pelo app do seu banco',
        ),
        if (credito)
          _opcao(
            FormaPagamento.cartaoCredito,
            Phosphor.creditCard,
            'Cartão de crédito',
            'Pague agora, à vista',
          ),
        if (debito)
          _opcao(
            FormaPagamento.cartaoDebito,
            Phosphor.cardholder,
            'Cartão de débito',
            'Pague agora, confirmando no seu banco',
          ),
        _opcao(
          FormaPagamento.naBarbearia,
          Phosphor.storefront,
          'Na barbearia',
          'Pague no dia, direto no local',
        ),
      ],
    );
  }

  Widget _opcao(
    FormaPagamento forma,
    IconData icone,
    String titulo,
    String descricao,
  ) {
    final bool marcada = forma == selecionada;

    return Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.small + 3),
      child: Semantics(
        button: true,
        selected: marcada,
        child: GestureDetector(
          key: Key('forma_${forma.name}'),
          onTap: () => onSelecionar(forma),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.all(AppSpacing.normal + 2),
            decoration: BoxDecoration(
              color: marcada
                  ? local.AppColors.primary.withValues(alpha: 0.06)
                  : local.AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.externo),
              border: Border.all(
                width: 1.5,
                color: marcada
                    ? local.AppColors.primary
                    : local.AppColors.contorno,
              ),
            ),
            child: Row(
              children: <Widget>[
                appContainer(
                  width: 42,
                  height: 42,
                  backgroundColor: local.AppColors.primary.withValues(
                    alpha: 0.08,
                  ),
                  radius: BorderRadius.circular(AppRadii.interno + 2),
                  child: Center(
                    child: Icon(
                      icone,
                      size: 21,
                      color: local.AppColors.primary,
                    ),
                  ),
                ),
                appSizedBox(width: AppSpacing.normal + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      appText(
                        titulo,
                        bold: true,
                        fontFamily: AppFonts.titulo,
                        color: local.AppColors.text,
                        fontSize: AppFontSizes.verySmall + 1,
                      ),
                      appText(
                        descricao,
                        color: local.AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ],
                  ),
                ),
                appSizedBox(width: AppSpacing.small),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: marcada ? local.AppColors.primary : null,
                    border: Border.all(
                      width: 1.5,
                      color: marcada
                          ? local.AppColors.primary
                          : local.AppColors.contorno,
                    ),
                  ),
                  child: marcada
                      ? const Icon(
                          Phosphor.check,
                          size: 12,
                          color: local.AppColors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
