import 'dart:convert';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/functions/api_error.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/pages/agendamento/agendamento_service.dart';
import 'package:app_razor/pages/agendamentos/agendamentos_service.dart';
import 'package:app_razor/pages/agendamentos/widgets/falta_aviso.dart';
import 'package:app_razor/widgets/app_elevated_button.dart';
import 'package:app_razor/widgets/app_header_razor.dart';
import 'package:app_razor/widgets/app_loading.dart';
import 'package:app_razor/widgets/app_scaffold_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

typedef BuscarContextoRemarcacao =
    Future<AppResponse> Function({required int idBarbearia, bool forceRefresh});

typedef BuscarHorariosRemarcacao =
    Future<AppResponse> Function({
      required int idBarbearia,
      required int idFuncionarioBarbearia,
      required List<int> idsBarbeariaServico,
      required String data,
      List<int> ignorar,
      bool forceRefresh,
    });

typedef EnviarRemarcacao =
    Future<AppResponse> Function({
      required int id,
      required String dataAgendamento,
      required String horaInicio,
      int? idFuncionarioBarbearia,
    });

/// Abre a remarcação da falta. Devolve true quando o horário foi remarcado
/// (a agenda avisa e recarrega).
Future<bool> openRemarcarFalta(
  BuildContext context, {
  required AgendamentoModel agendamento,
}) async {
  final bool? remarcado = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (BuildContext context) =>
          RemarcarFaltaPage(agendamento: agendamento),
    ),
  );
  return remarcado ?? false;
}

/// Novo dia e horário para o serviço em que o cliente faltou: o mesmo serviço,
/// com o mesmo profissional ou outro que o faça. O valor pago vai junto.
class RemarcarFaltaPage extends StatefulWidget {
  const RemarcarFaltaPage({
    super.key,
    required this.agendamento,
    @visibleForTesting this.buscarContexto,
    @visibleForTesting this.buscarHorarios,
    @visibleForTesting this.enviar,
    @visibleForTesting this.agora,
  });

  final AgendamentoModel agendamento;
  final BuscarContextoRemarcacao? buscarContexto;
  final BuscarHorariosRemarcacao? buscarHorarios;
  final EnviarRemarcacao? enviar;
  final DateTime Function()? agora;

  @override
  State<RemarcarFaltaPage> createState() => _RemarcarFaltaPageState();
}

class _RemarcarFaltaPageState extends State<RemarcarFaltaPage> {
  /// Quantos dias aparecem para escolher, a partir de hoje.
  static const int _dias = 14;

  List<AgendamentoFuncionarioOpcao> _profissionais =
      <AgendamentoFuncionarioOpcao>[];
  int? _idProfissional;
  late DateTime _dia;
  List<AgendamentoHorarioModel> _horarios = <AgendamentoHorarioModel>[];
  String? _motivoSemHorario;
  String? _hora;
  bool _carregandoContexto = true;
  bool _carregandoHorarios = false;
  bool _enviando = false;
  String? _erro;

  AgendamentoModel get _ag => widget.agendamento;

  DateTime get _agora => (widget.agora ?? DateTime.now)();

  DateTime get _hoje {
    final DateTime agora = _agora;
    return DateTime(agora.year, agora.month, agora.day);
  }

  @override
  void initState() {
    super.initState();
    _dia = _hoje;
    _idProfissional = _ag.idFuncionarioBarbearia;
    _carregarContexto();
  }

  Future<void> _carregarContexto() async {
    final int? idBarbearia = _ag.idBarbearia;
    if (idBarbearia == null) {
      setState(() {
        _carregandoContexto = false;
        _erro = 'Não foi possível abrir esta barbearia.';
      });
      return;
    }
    try {
      final AppResponse response =
          await (widget.buscarContexto ?? getAgendamentoContexto)(
            idBarbearia: idBarbearia,
            forceRefresh: true,
          );
      final AgendamentoContextoModel contexto =
          AgendamentoContextoModel.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>,
          );
      final List<AgendamentoFuncionarioOpcao> fazem = contexto.funcionarios
          .where(
            (AgendamentoFuncionarioOpcao f) =>
                f.id != null && f.realizaServico(_ag.idBarbeariaServico),
          )
          .toList();
      if (!mounted) {
        return;
      }
      setState(() {
        _profissionais = fazem;
        _carregandoContexto = false;
        if (fazem.every(
          (AgendamentoFuncionarioOpcao f) => f.id != _idProfissional,
        )) {
          _idProfissional = fazem.isEmpty ? null : fazem.first.id;
        }
      });
      await _carregarHorarios();
    } catch (e) {
      if (mounted) {
        setState(() {
          _carregandoContexto = false;
          _erro = errorModelFromApi(e).mensagem;
        });
      }
    }
  }

  Future<void> _carregarHorarios() async {
    final int? idBarbearia = _ag.idBarbearia;
    final int? idServico = _ag.idBarbeariaServico;
    final int? idProfissional = _idProfissional;
    if (idBarbearia == null || idServico == null || idProfissional == null) {
      return;
    }
    final DateTime dia = _dia;
    setState(() {
      _carregandoHorarios = true;
      _hora = null;
      _horarios = <AgendamentoHorarioModel>[];
      _motivoSemHorario = null;
    });
    try {
      final AppResponse response =
          await (widget.buscarHorarios ?? getHorariosDisponiveis)(
            idBarbearia: idBarbearia,
            idFuncionarioBarbearia: idProfissional,
            idsBarbeariaServico: <int>[idServico],
            data: _iso(dia),
            forceRefresh: true,
          );
      final Map<String, dynamic> json =
          jsonDecode(response.body) as Map<String, dynamic>;
      final dynamic lista = json['horarios'];
      final List<AgendamentoHorarioModel> horarios = lista is List
          ? lista
                .whereType<Map>()
                .map(
                  (Map<dynamic, dynamic> item) =>
                      AgendamentoHorarioModel.fromJson(
                        Map<String, dynamic>.from(item),
                      ),
                )
                .where((AgendamentoHorarioModel h) => h.disponivel)
                .toList()
          : <AgendamentoHorarioModel>[];
      // Outra escolha chegou antes desta resposta: ela vale.
      if (!mounted || dia != _dia || idProfissional != _idProfissional) {
        return;
      }
      setState(() {
        _horarios = horarios;
        _motivoSemHorario = json['motivo'] as String?;
        _carregandoHorarios = false;
      });
    } catch (e) {
      if (mounted && dia == _dia) {
        setState(() {
          _carregandoHorarios = false;
          _motivoSemHorario = errorModelFromApi(e).mensagem;
        });
      }
    }
  }

  Future<void> _confirmar() async {
    final int? id = _ag.id;
    final String? hora = _hora;
    if (id == null || hora == null || _enviando) {
      return;
    }
    setState(() => _enviando = true);
    try {
      await (widget.enviar ?? remarcarFalta)(
        id: id,
        dataAgendamento: _iso(_dia),
        horaInicio: hora,
        idFuncionarioBarbearia: _idProfissional,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _enviando = false);
        showSnackbarError(message: errorModelFromApi(e).mensagem);
        await _carregarHorarios();
      }
    }
  }

  DateTime? get _inicioEscolhido {
    final String? hora = _hora;
    if (hora == null || hora.length < 5) {
      return null;
    }
    return DateTime(
      _dia.year,
      _dia.month,
      _dia.day,
      int.parse(hora.substring(0, 2)),
      int.parse(hora.substring(3, 5)),
    );
  }

  static String _iso(DateTime dia) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dia.year}-${dois(dia.month)}-${dois(dia.day)}';
  }

  @override
  Widget build(BuildContext context) {
    return scaffoldRazor(
      title: 'Remarcar horário',
      body: _carregandoContexto
          ? Center(child: appLoadingRazor())
          : ListView(
              padding: EdgeInsets.all(AppSpacing.medium),
              children: <Widget>[
                _resumo(),
                appSizedBox(height: AppSpacing.normal),
                FaltaAviso(agendamento: _ag, agora: _agora),
                if (_erro != null) ...[
                  appSizedBox(height: AppSpacing.medium),
                  _mensagem(_erro!),
                ] else ...[
                  if (_profissionais.length > 1) ...[
                    _titulo('Profissional'),
                    _escolhaProfissional(),
                  ],
                  _titulo('Dia'),
                  _escolhaDia(),
                  _titulo('Horário'),
                  _escolhaHorario(),
                ],
              ],
            ),
      bottomNavigationBar: _erro != null || _carregandoContexto
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.medium,
                  AppSpacing.small,
                  AppSpacing.medium,
                  AppSpacing.small,
                ),
                child: appElevatedButtonRazor(
                  title: _enviando
                      ? 'Remarcando...'
                      : _hora == null
                      ? 'Escolha o horário'
                      : 'Remarcar para ${diaHoraFalta(_inicioEscolhido!)}',
                  padding: 0,
                  height: 52,
                  color: _hora == null
                      ? local.AppColors.statusFechado
                      : local.AppColors.primary,
                  onTap: _hora == null ? () {} : _confirmar,
                ),
              ),
            ),
    );
  }

  Widget _resumo() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppEstilo.campoFundo,
        borderRadius: BorderRadius.circular(AppEstilo.raioCampo + 4),
      ),
      child: Row(
        children: <Widget>[
          Icon(Phosphor.scissors, size: 20, color: local.AppColors.primary),
          appSizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                appText(
                  _ag.nomeServico ?? 'Serviço',
                  bold: true,
                  color: local.AppColors.text,
                  fontSize: 15,
                ),
                if (_ag.nomeBarbearia != null)
                  appText(
                    _ag.nomeBarbearia!,
                    color: local.AppColors.textSecondary,
                    fontSize: 12,
                  ),
              ],
            ),
          ),
          if (_ag.preco != null)
            appText(
              formataDinheiro(_ag.preco!),
              bold: true,
              color: local.AppColors.primary,
              fontSize: 15,
            ),
        ],
      ),
    );
  }

  Widget _titulo(String texto) {
    return Padding(
      padding: EdgeInsets.only(
        top: AppSpacing.medium,
        bottom: AppSpacing.small,
        left: 2,
      ),
      child: appText(
        texto.toUpperCase(),
        bold: true,
        color: local.AppColors.textSecondary,
        fontSize: 11,
      ),
    );
  }

  Widget _chip({
    required String texto,
    required bool selecionado,
    required VoidCallback onTap,
    String? subtitulo,
    Key? key,
  }) {
    return Material(
      key: key,
      color: selecionado ? local.AppColors.primary : AppEstilo.campoFundo,
      borderRadius: BorderRadius.circular(AppEstilo.raioCampo),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppEstilo.raioCampo),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (subtitulo != null)
                appText(
                  subtitulo,
                  bold: true,
                  fontSize: 10,
                  color: selecionado
                      ? local.AppColors.white
                      : local.AppColors.textSecondary,
                ),
              appText(
                texto,
                bold: true,
                fontSize: 14,
                color: selecionado
                    ? local.AppColors.white
                    : local.AppColors.text,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _escolhaProfissional() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final AgendamentoFuncionarioOpcao p in _profissionais)
          _chip(
            texto: p.nome ?? 'Profissional',
            selecionado: p.id == _idProfissional,
            onTap: () {
              if (p.id == _idProfissional) {
                return;
              }
              setState(() => _idProfissional = p.id);
              _carregarHorarios();
            },
          ),
      ],
    );
  }

  static const List<String> _semana = <String>[
    'SEG',
    'TER',
    'QUA',
    'QUI',
    'SEX',
    'SÁB',
    'DOM',
  ];

  Widget _escolhaDia() {
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _dias,
        separatorBuilder: (BuildContext _, int i) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final DateTime dia = _hoje.add(Duration(days: i));
          return _chip(
            key: ValueKey<String>('dia-${_iso(dia)}'),
            subtitulo: i == 0
                ? 'HOJE'
                : i == 1
                ? 'AMANHÃ'
                : _semana[dia.weekday - 1],
            texto:
                '${dia.day.toString().padLeft(2, '0')}/'
                '${dia.month.toString().padLeft(2, '0')}',
            selecionado: dia == _dia,
            onTap: () {
              if (dia == _dia) {
                return;
              }
              setState(() => _dia = dia);
              _carregarHorarios();
            },
          );
        },
      ),
    );
  }

  Widget _escolhaHorario() {
    if (_profissionais.isEmpty) {
      return _mensagem(
        'Nenhum profissional faz este serviço no momento. Fale com a barbearia.',
      );
    }
    if (_carregandoHorarios) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(child: appLoadingRazor(size: 36)),
      );
    }
    if (_horarios.isEmpty) {
      return _mensagem(
        _motivoSemHorario ??
            'Sem horários livres neste dia. Escolha outro dia.',
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final AgendamentoHorarioModel h in _horarios)
          _chip(
            key: ValueKey<String>('hora-${h.label}'),
            texto: h.label,
            selecionado: h.label == _hora,
            onTap: () => setState(() => _hora = h.label),
          ),
      ],
    );
  }

  Widget _mensagem(String texto) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        texto,
        style: TextStyle(
          fontFamily: AppFonts.family,
          fontSize: 13,
          height: 1.4,
          color: local.AppColors.textSecondary,
        ),
      ),
    );
  }
}
