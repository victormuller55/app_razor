import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/functions/presenca_localizacao.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

/// Texto da chegada no card: aguardando, perto da barbearia ou presença confirmada (e por qual meio).
/// Null quando não há o que mostrar.
String? textoChegada(
  AgendamentoModel agendamento, {
  required bool naJanela,
  required bool perto,
}) {
  if (agendamento.confirmado) {
    return switch (agendamento.meioConfirmacaoPresenca) {
      'LOCALIZACAO' => 'Presença confirmada por você',
      'QR' => 'Presença confirmada via QR Code',
      'MANUAL' => 'Presença confirmada pela barbearia',
      _ => 'Presença confirmada',
    };
  }
  if (!agendamento.aguardando || !naJanela) {
    return null;
  }
  return perto
      ? 'Você está próximo da barbearia. Confirme sua presença.'
      : 'Aguardando chegada';
}

/// Linha leve abaixo do cabeçalho do card. [naJanela]: o horário já pode ser confirmado pela localização.
class ChegadaStatus extends StatelessWidget {
  const ChegadaStatus({
    super.key,
    required this.agendamento,
    required this.naJanela,
  });

  final AgendamentoModel agendamento;
  final bool naJanela;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<int>>(
      valueListenable: PresencaPorPerto.instance.pertos,
      builder: (BuildContext context, Set<int> pertos, Widget? _) {
        final bool perto = pertos.contains(agendamento.id);
        final String? texto = textoChegada(
          agendamento,
          naJanela: naJanela,
          perto: perto,
        );
        if (texto == null) {
          return const SizedBox.shrink();
        }
        final bool destaque = agendamento.confirmado || perto;
        final Color cor = destaque
            ? local.AppColors.statusAberto
            : local.AppColors.textSecondary;
        return Padding(
          padding: EdgeInsets.only(top: AppSpacing.small + 2),
          child: Row(
            children: <Widget>[
              Icon(
                agendamento.confirmado ? Phosphor.checkCircle : Phosphor.mapPin,
                size: 15,
                color: cor,
              ),
              appSizedBox(width: 6),
              Expanded(
                child: appText(
                  texto,
                  bold: destaque,
                  color: cor,
                  fontSize: 12,
                  maxLines: 2,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
