import 'dart:async';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/functions/agendamentos_atualizados.dart';
import 'package:app_razor/functions/api_error.dart';
import 'package:app_razor/functions/lembrete_agendamento.dart';
import 'package:app_razor/functions/presenca_localizacao.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/politica_agendamento_model.dart';
import 'package:app_razor/widgets/app_elevated_button.dart';
import 'package:app_razor/widgets/app_folha_modal.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:muller_package/muller_package.dart';

Future<bool> _folha(
  BuildContext context, {
  required String titulo,
  required String subtitulo,
  required IconData icone,
  Color? corIcone,
  List<Widget> conteudo = const <Widget>[],
  required String confirmar,
  String? voltar,
  Color? corConfirmar,
}) async {
  final bool? resposta = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext modal) => FolhaModal(
      titulo: titulo,
      subtitulo: subtitulo,
      icone: icone,
      corIcone: corIcone,
      centralizado: true,
      conteudo: conteudo,
      acoes: <Widget>[
        appElevatedButtonRazor(
          title: confirmar,
          padding: 0,
          height: 50,
          color: corConfirmar,
          onTap: () => Navigator.of(modal).pop(true),
        ),
        if (voltar != null)
          appElevatedButtonRazorTransparent(
            title: voltar,
            padding: 0,
            height: 50,
            onTap: () => Navigator.of(modal).pop(false),
          ),
      ],
    ),
  );
  return resposta ?? false;
}

/// Antes do pedido do sistema: para que serve a localização.
Future<bool> showExplicacaoLocalizacaoModal(BuildContext context) {
  return _folha(
    context,
    titulo: 'Confirme sua presença automaticamente!',
    subtitulo:
        'O Cortaro utiliza sua localização para identificar quando você chega próximo à barbearia onde possui '
        'um agendamento.\n\nAssim, você poderá confirmar sua presença sem precisar utilizar QR Code.',
    icone: Phosphor.mapPin,
    conteudo: const <Widget>[
      AvisoModal(
        icone: Phosphor.info,
        texto:
            'A localização só é usada com o app aberto, perto do horário do seu agendamento. Sem ela, o QR Code '
            'continua valendo.',
      ),
    ],
    confirmar: 'Ativar localização',
    voltar: 'Agora não',
  );
}

/// O cliente chegou perto da barbearia de um agendamento que pode ser confirmado.
Future<bool> showChegouNaBarbeariaModal(
  BuildContext context,
  AgendamentoModel agendamento,
) {
  final String detalhe = <String>[
    if (agendamento.nomeServico != null) agendamento.nomeServico!,
    if (agendamento.nomeBarbearia != null) agendamento.nomeBarbearia!,
    if (agendamento.horaLabel.isNotEmpty) agendamento.horaLabel,
  ].join(' · ');

  return _folha(
    context,
    titulo: 'Você chegou à barbearia?',
    subtitulo:
        'Identificamos que você está próximo da barbearia onde possui um agendamento. Confirme sua presença '
        'para evitar problemas com seu agendamento.',
    icone: Phosphor.mapPin,
    corIcone: local.AppColors.statusAberto,
    conteudo: <Widget>[
      if (detalhe.isNotEmpty) AvisoModal(icone: Phosphor.scissors, texto: detalhe),
    ],
    confirmar: 'Confirmar presença',
    corConfirmar: local.AppColors.statusAberto,
    voltar: 'Agora não',
  );
}

Future<void> showPresencaConfirmadaModal(BuildContext context) {
  return _folha(
    context,
    titulo: 'Presença confirmada!',
    subtitulo: 'Seu comparecimento foi registrado com sucesso. Bom atendimento!',
    icone: Phosphor.checkCircle,
    corIcone: local.AppColors.statusAberto,
    confirmar: 'Fechar',
  );
}

/// Localização desligada, negada de vez ou aproximada: explica o que fazer e lembra do QR Code.
Future<void> _showAjusteModal(BuildContext context, SituacaoLocalizacao situacao) async {
  final (String titulo, String texto) = switch (situacao) {
    SituacaoLocalizacao.desligada => (
      'Ative a localização',
      'A localização do celular está desligada. Ative-a para confirmar sua presença ao chegar, ou mostre o QR '
          'Code ao barbeiro.',
    ),
    SituacaoLocalizacao.aproximada => (
      'Ative a localização precisa',
      'Para saber se você está na barbearia, o Cortaro precisa da localização precisa. Nos ajustes do app, em '
          'Localização, ative "Localização precisa" (iPhone) ou "Usar local exato" (Android). Você também pode '
          'mostrar o QR Code ao barbeiro.',
    ),
    _ => (
      'Permita a localização',
      'A localização do Cortaro está bloqueada. Permita nos ajustes do app para confirmar sua presença ao '
          'chegar, ou mostre o QR Code ao barbeiro.',
    ),
  };
  final bool abrir = await _folha(
    context,
    titulo: titulo,
    subtitulo: texto,
    icone: Phosphor.mapPin,
    corIcone: local.AppColors.danger,
    confirmar: 'Abrir ajustes',
    voltar: 'Agora não',
  );
  if (abrir) {
    if (situacao == SituacaoLocalizacao.desligada) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}

/// Deixa a localização pronta: explica e pede quando ainda não foi pedida, orienta quando está desligada,
/// bloqueada ou aproximada. Com [explicar] falso (aviso automático), não mostra nada se precisar pedir.
Future<bool> garantirLocalizacao(BuildContext context, {bool explicar = true}) async {
  final PresencaPorPerto presenca = PresencaPorPerto.instance;
  SituacaoLocalizacao situacao = await presenca.situacao();
  if (situacao == SituacaoLocalizacao.semPermissao) {
    if (!explicar || !context.mounted) {
      return false;
    }
    final bool ativar = await showExplicacaoLocalizacaoModal(context);
    await presenca.marcarExplicacaoVista();
    if (!ativar) {
      return false;
    }
    situacao = await presenca.pedirPermissao();
  } else if (situacao == SituacaoLocalizacao.aproximada) {
    situacao = await presenca.pedirPermissao();
  }
  if (situacao == SituacaoLocalizacao.pronta) {
    return true;
  }
  if (situacao != SituacaoLocalizacao.semPermissao && explicar && context.mounted) {
    await _showAjusteModal(context, situacao);
  } else if (situacao == SituacaoLocalizacao.semPermissao) {
    showSnackbarWarning(
      message: 'Sem a localização, mostre o QR Code ao barbeiro para confirmar sua presença.',
    );
  }
  return false;
}

/// Envia a confirmação com a posição já lida; mostra "Presença confirmada!" e atualiza a agenda.
Future<bool> enviarPresenca(BuildContext context, Chegada chegada) async {
  final NavigatorState navegador = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    await PresencaPorPerto.instance.confirmar(chegada.agendamento, chegada.posicao);
    navegador.pop();
    avisarAgendamentosAtualizados();
    unawaited(LembreteAgendamento.instance.atualizar());
    if (context.mounted) {
      await showPresencaConfirmadaModal(context);
    }
    return true;
  } catch (e) {
    navegador.pop();
    // Já confirmado (pelo QR, por exemplo) ou mudou de situação: a agenda mostra o estado atual.
    avisarAgendamentosAtualizados();
    showSnackbarError(message: errorModelFromApi(e).mensagem);
    return false;
  }
}

/// Botão "Confirmar presença" do card: confere a localização agora e confirma com o toque.
Future<bool> confirmarPresencaPeloBotao(
  BuildContext context,
  AgendamentoModel agendamento,
  PoliticaAgendamentoModel politica,
) async {
  if (!await garantirLocalizacao(context) || !context.mounted) {
    return false;
  }
  final Position? posicao = await PresencaPorPerto.instance.posicao();
  if (posicao == null) {
    showSnackbarWarning(message: presencaMensagemSemPosicao);
    return false;
  }
  if (posicao.accuracy > politica.presencaPrecisaoMaximaMetros) {
    showSnackbarWarning(
      message: 'Sua localização está imprecisa agora. Tente perto de uma janela ou mostre o QR Code ao barbeiro.',
    );
    return false;
  }
  final bool perto = pertoDaPosicao(
    <AgendamentoModel>[agendamento],
    posicao.latitude,
    posicao.longitude,
    politica.presencaRaioMetros,
  ).isNotEmpty;
  if (!perto) {
    showSnackbarWarning(message: presencaMensagemLonge);
    return false;
  }
  if (!context.mounted) {
    return false;
  }
  return enviarPresenca(context, Chegada(agendamento, posicao));
}
