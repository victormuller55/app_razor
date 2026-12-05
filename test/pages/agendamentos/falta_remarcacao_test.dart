import 'dart:convert';

import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/models/politica_agendamento_model.dart';
import 'package:app_razor/pages/agendamentos/remarcar_falta_page.dart';
import 'package:app_razor/pages/agendamentos/widgets/agendamento_lista_card.dart';
import 'package:app_razor/pages/agendamentos/widgets/cancelar_agendamento_modal.dart';
import 'package:app_razor/pages/agendamentos/widgets/falta_aviso.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muller_package/muller_package.dart';

/// Falta às 14:00 de 05/12, registrada às 14:15: pode remarcar até 06/12 14:15.
AgendamentoModel _falta({
  String? statusPagamento = 'APROVADO',
  String status = 'NO_SHOW',
  String? prazo = '2026-12-06T14:15:00',
  bool podeRemarcar = true,
  String? remarcadoEm,
  String? acertadoEm,
}) {
  return AgendamentoModel.fromJson(<String, dynamic>{
    'id': 9,
    'id_barbearia': 3,
    'id_funcionario_barbearia': 5,
    'id_barbearia_servico': 8,
    'nome_servico': 'Corte',
    'nome_barbearia': 'Navalha Prime',
    'data_agendamento': '2026-12-05',
    'hora_inicio': '14:00',
    'hora_fim': '14:30',
    'status': status,
    'preco': 60.0,
    'status_pagamento': statusPagamento,
    'data_no_show': '2026-12-05T14:15:00',
    'prazo_remarcacao_falta': prazo,
    'pode_remarcar_falta': podeRemarcar,
    'horario_falta': '2026-12-05T14:00:00',
    'data_remarcacao_falta': remarcadoEm,
    'valor_retido_falta': 18.0,
    'data_acerto_falta': acertadoEm,
  });
}

final DateTime _dentroDoPrazo = DateTime(2026, 12, 5, 18);
final DateTime _depoisDoPrazo = DateTime(2026, 12, 6, 15);

void main() {
  final String retido = formataDinheiro(18);
  final String devolvido = formataDinheiro(42);

  group('modelo', () {
    test('lê a falta da API e calcula a divisão 30/70', () {
      final AgendamentoModel ag = _falta();

      expect(ag.faltou, isTrue);
      expect(ag.podeRemarcarFaltaEm(_dentroDoPrazo), isTrue);
      expect(ag.podeRemarcarFaltaEm(_depoisDoPrazo), isFalse);
      expect(ag.retencaoFalta, 18);
      expect(ag.devolucaoFalta, 42);
      expect(ag.percentualRetencaoFalta, 30);
    });

    test('a política da API traz o prazo e a retenção da falta', () {
      final PoliticaAgendamentoModel politica =
          PoliticaAgendamentoModel.fromJson(<String, dynamic>{
            'prazo_remarcacao_falta_horas': 24,
            'retencao_falta_percentual': 30,
          });

      expect(politica.prazoRemarcacaoLabel, '24 horas (1 dia)');
      expect(politica.devolucaoFaltaPercentual, 70);
      final String regras = PoliticaAgendamentoModel.padrao.regrasParaExibir
          .join(' ');
      expect(regras, contains('24 horas (1 dia) para remarcar'));
      expect(regras, contains('30% do valor do serviço fica com a barbearia'));
      expect(regras, contains('70% são devolvidos'));
      expect(regras, isNot(contains('não comparecimento, sem multa')));
    });
  });

  group('textos da falta', () {
    test('dentro do prazo: prazo e o que acontece com o valor pago', () {
      final textos = textosFalta(_falta(), _dentroDoPrazo)!;

      expect(textos.alerta, isTrue);
      expect(textos.linhas.first, contains('dom., 06/12 às 14:15'));
      expect(textos.linhas.first, contains('sem perder nada'));
      expect(
        textos.linhas.last,
        'Se não remarcar até lá, $retido (30%) fica com a barbearia e '
        '$devolvido (70%) volta para você pelo Mercado Pago.',
      );
    });

    test('sem pagamento pelo app não há cobrança', () {
      final textos = textosFalta(
        _falta(statusPagamento: null),
        _dentroDoPrazo,
      )!;

      expect(textos.linhas.last, contains('não gera cobrança'));
    });

    test('depois do prazo mostra o acerto', () {
      final textos = textosFalta(
        _falta(acertadoEm: '2026-12-06T14:15:00'),
        _depoisDoPrazo,
      )!;

      expect(textos.alerta, isFalse);
      expect(textos.titulo, 'Prazo para remarcar encerrado');
      expect(textos.linhas.single, startsWith('$retido (30%) fica'));
    });

    test(
      'remarcado: avisa que não remarca de novo e a retenção ao cancelar',
      () {
        final textos = textosFalta(
          _falta(
            status: 'AGENDADO',
            podeRemarcar: false,
            remarcadoEm: '2026-12-05T18:00:00',
          ),
          _dentroDoPrazo,
        )!;

        expect(textos.titulo, 'Remarcado depois de uma falta');
        expect(textos.linhas.first, contains('sáb., 05/12 às 14:00'));
        expect(textos.linhas.last, contains('se você cancelar ou faltar'));
      },
    );

    test('horário comum não tem aviso de falta', () {
      expect(
        textosFalta(
          AgendamentoModel(id: 1, status: 'AGENDADO', preco: 60),
          _dentroDoPrazo,
        ),
        isNull,
      );
    });
  });

  group('card', () {
    testWidgets('falta no prazo mostra o aviso e "Remarcar sem custo"', (
      WidgetTester tester,
    ) async {
      int remarcar = 0;
      // Prazo bem no futuro: o card usa o relógio real.
      final AgendamentoModel ag = _falta(
        prazo: DateTime.now()
            .add(const Duration(hours: 20))
            .toIso8601String()
            .substring(0, 19),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: agendamentoListaCard(
                agendamento: ag,
                onRemarcarFalta: () => remarcar++,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Você faltou neste horário'), findsOneWidget);
      expect(find.textContaining('$devolvido (70%) volta'), findsOneWidget);
      await tester.tap(find.text('Remarcar sem custo'));
      expect(remarcar, 1);
    });

    testWidgets('prazo vencido não oferece remarcar', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: agendamentoListaCard(
                agendamento: _falta(prazo: '2020-01-01T00:00:00'),
                onRemarcarFalta: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Remarcar sem custo'), findsNothing);
    });
  });

  testWidgets('cancelar o remarcado mostra quanto fica e quanto volta', (
    WidgetTester tester,
  ) async {
    final AgendamentoModel ag = _falta(
      status: 'AGENDADO',
      podeRemarcar: false,
      remarcadoEm: '2026-12-05T18:00:00',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CancelarAgendamentoSheet(
            onConfirmar: (_) {},
            onVoltar: () {},
            politica: PoliticaAgendamentoModel.padrao,
            agora: _dentroDoPrazo,
            inicio: DateTime(2026, 12, 8, 10),
            pagoPeloApp: true,
            retencaoFalta: retencaoAoCancelar(<AgendamentoModel>[ag]),
          ),
        ),
      ),
    );

    expect(
      find.textContaining(
        'Ao cancelar, $retido (30%) fica com a barbearia e $devolvido (70%) volta',
      ),
      findsOneWidget,
    );
    expect(retencaoAoCancelar(<AgendamentoModel>[_falta()]), isNull);
  });

  testWidgets('remarcar escolhe dia e horário e envia para a API', (
    WidgetTester tester,
  ) async {
    final List<Map<String, dynamic>> enviados = <Map<String, dynamic>>[];
    final List<String> diasConsultados = <String>[];
    bool? resultado;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  resultado = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => RemarcarFaltaPage(
                        agendamento: _falta(),
                        agora: () => _dentroDoPrazo,
                        buscarContexto:
                            ({
                              required int idBarbearia,
                              bool forceRefresh = false,
                            }) async => AppResponse(
                              statusCode: 200,
                              body: jsonEncode(<String, dynamic>{
                                'funcionarios': <Map<String, dynamic>>[
                                  <String, dynamic>{
                                    'id': 5,
                                    'nome': 'Alex',
                                    'ids_servicos': <int>[8],
                                  },
                                  <String, dynamic>{
                                    'id': 6,
                                    'nome': 'Bruno',
                                    'ids_servicos': <int>[99],
                                  },
                                ],
                              }),
                            ),
                        buscarHorarios:
                            ({
                              required int idBarbearia,
                              required int idFuncionarioBarbearia,
                              required List<int> idsBarbeariaServico,
                              required String data,
                              List<int> ignorar = const <int>[],
                              bool forceRefresh = false,
                            }) async {
                              diasConsultados.add(data);
                              return AppResponse(
                                statusCode: 200,
                                body: jsonEncode(<String, dynamic>{
                                  'horarios': <Map<String, dynamic>>[
                                    <String, dynamic>{
                                      'hora_inicio': '10:00',
                                      'disponivel': true,
                                    },
                                    <String, dynamic>{
                                      'hora_inicio': '10:30',
                                      'disponivel': false,
                                    },
                                  ],
                                }),
                              );
                            },
                        enviar:
                            ({
                              required int id,
                              required String dataAgendamento,
                              required String horaInicio,
                              int? idFuncionarioBarbearia,
                            }) async {
                              enviados.add(<String, dynamic>{
                                'id': id,
                                'data': dataAgendamento,
                                'hora': horaInicio,
                                'profissional': idFuncionarioBarbearia,
                              });
                              return AppResponse(statusCode: 200, body: '{}');
                            },
                      ),
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    // Só quem faz o serviço aparece: com um profissional, não há escolha.
    expect(find.text('Bruno'), findsNothing);
    expect(diasConsultados, <String>['2026-12-05']);
    expect(find.text('10:30'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('dia-2026-12-06')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10:00'));
    await tester.pumpAndSettle();
    expect(find.text('REMARCAR PARA DOM., 06/12 ÀS 10:00'), findsOneWidget);

    await tester.tap(find.text('REMARCAR PARA DOM., 06/12 ÀS 10:00'));
    await tester.pumpAndSettle();

    expect(enviados, <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 9,
        'data': '2026-12-06',
        'hora': '10:00',
        'profissional': 5,
      },
    ]);
    expect(resultado, isTrue);
  });
}
