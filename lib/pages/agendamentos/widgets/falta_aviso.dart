import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/widgets/app_header_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

const List<String> _diasCurtos = <String>[
  'seg.',
  'ter.',
  'qua.',
  'qui.',
  'sex.',
  'sáb.',
  'dom.',
];

/// "sáb., 06/12 às 14:15".
String diaHoraFalta(DateTime data) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${_diasCurtos[data.weekday - 1]}, ${dois(data.day)}/${dois(data.month)} '
      'às ${dois(data.hour)}:${dois(data.minute)}';
}

/// O que acontece com o dinheiro numa falta, com valores: "R$ 18,00 (30%) fica
/// com a barbearia e R$ 42,00 (70%) volta para você". Null sem preço.
String? divisaoFalta(AgendamentoModel agendamento) {
  final double? retido = agendamento.retencaoFalta;
  final double? devolvido = agendamento.devolucaoFalta;
  if (retido == null || devolvido == null) {
    return null;
  }
  final int percentual = agendamento.percentualRetencaoFalta;
  return '${formataDinheiro(retido)} ($percentual%) fica com a barbearia e '
      '${formataDinheiro(devolvido)} (${100 - percentual}%) volta para você '
      'pelo Mercado Pago';
}

/// Título e linhas do aviso de falta para o cliente; null quando o horário não
/// tem nada de falta para explicar.
({String titulo, List<String> linhas, bool alerta})? textosFalta(
  AgendamentoModel agendamento,
  DateTime agora,
) {
  final bool pago = agendamento.pagoPeloApp;
  final String? divisao = divisaoFalta(agendamento);

  if (agendamento.podeRemarcarFaltaEm(agora)) {
    return (
      titulo: 'Você faltou neste horário',
      alerta: true,
      linhas: <String>[
        'Remarque até ${diaHoraFalta(agendamento.prazoRemarcacao!)} sem perder '
            'nada: o valor pago vai para o novo dia e nada é descontado.',
        if (pago && divisao != null)
          'Se não remarcar até lá, $divisao.'
        else
          'Você não pagou pelo app: a falta não gera cobrança.',
      ],
    );
  }

  if (agendamento.faltou && agendamento.prazoRemarcacao != null) {
    final bool segunda = agendamento.remarcadoAposFalta;
    return (
      titulo: segunda
          ? 'Falta no horário remarcado'
          : 'Prazo para remarcar encerrado',
      alerta: false,
      linhas: <String>[
        if (segunda)
          'Este horário já era a remarcação de uma falta e não pode ser '
              'remarcado de novo.',
        if (pago && divisao != null)
          '${_primeiraMaiuscula(divisao)}.'
        else
          'Você não pagou pelo app: a falta não gerou cobrança.',
      ],
    );
  }

  if (agendamento.remarcadoAposFalta && agendamento.aguardando) {
    final DateTime? antes = agendamento.horarioFalta == null
        ? null
        : DateTime.tryParse(agendamento.horarioFalta!);
    return (
      titulo: 'Remarcado depois de uma falta',
      alerta: false,
      linhas: <String>[
        if (antes != null)
          'Este horário substitui o de ${diaHoraFalta(antes)}, em que você '
              'não compareceu. O valor pago já está nele.',
        if (pago && divisao != null)
          'Ele não pode ser remarcado de novo pela regra de falta: se você '
              'cancelar ou faltar, $divisao.'
        else
          'Ele não pode ser remarcado de novo pela regra de falta.',
      ],
    );
  }

  return null;
}

String _primeiraMaiuscula(String texto) =>
    texto.isEmpty ? texto : texto[0].toUpperCase() + texto.substring(1);

/// Caixa com o aviso da falta (prazo para remarcar e o que acontece com o valor).
class FaltaAviso extends StatelessWidget {
  const FaltaAviso({super.key, required this.agendamento, required this.agora});

  final AgendamentoModel agendamento;
  final DateTime agora;

  /// Âmbar do aviso, mais claro no escuro para dar leitura.
  Color get _ambar => local.AppColors.escuro
      ? const Color(0xFFF5A524)
      : const Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    final textos = textosFalta(agendamento, agora);
    if (textos == null) {
      return const SizedBox.shrink();
    }
    final Color cor = textos.alerta ? _ambar : local.AppColors.textSecondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: textos.alerta
            ? cor.withValues(alpha: 0.1)
            : AppEstilo.campoFundo,
        borderRadius: BorderRadius.circular(AppEstilo.raioCampo),
        border: textos.alerta
            ? Border.all(color: cor.withValues(alpha: 0.35))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            textos.alerta ? Phosphor.warningCircle : Phosphor.info,
            size: 18,
            color: cor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                appText(
                  textos.titulo,
                  bold: true,
                  color: textos.alerta ? cor : local.AppColors.text,
                  fontSize: 13,
                ),
                for (final String linha in textos.linhas)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      linha,
                      style: TextStyle(
                        fontFamily: AppFonts.family,
                        fontSize: 12.5,
                        height: 1.4,
                        color: local.AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
