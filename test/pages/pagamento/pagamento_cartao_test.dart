import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/models/cartao_token_model.dart';
import 'package:app_razor/pages/pagamento/escolher_forma_pagamento.dart';
import 'package:app_razor/pages/pagamento/pagamento_bloc.dart';
import 'package:app_razor/pages/pagamento/pagamento_event.dart';
import 'package:app_razor/pages/pagamento/pagamento_modal.dart';
import 'package:app_razor/pages/pagamento/pagamento_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muller_package/muller_package.dart';

void main() {
  AppResponse resposta(String status, {String? detalhe}) => AppResponse(
    statusCode: 200,
    body:
        '{"id": 1, "status": "$status", "valor_total": 40.0, "tipo_pagamento": "credit_card"'
        '${detalhe == null ? '' : ', "status_detalhe": "$detalhe"'}}',
  );

  Future<void> abrir(WidgetTester tester, Future<void> Function(BuildContext) acao) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => acao(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  PagamentoBloc bloc(Future<AppResponse> Function() iniciar) => PagamentoBloc(
    idAgendamento: 7,
    iniciar: ({required int idAgendamento}) => iniciar(),
    consultar: ({required int idAgendamento}) async => resposta('PROCESSANDO'),
  );

  testWidgets('aprovado mostra o comprovante do cartão', (WidgetTester tester) async {
    bool? pago;
    await abrir(tester, (BuildContext c) async {
      pago = await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async => resposta('APROVADO')),
        onOutroCartao: () {},
      );
    });
    expect(find.text('Pagamento confirmado!'), findsOneWidget);
    expect(find.text('Comprovante do cartão'), findsOneWidget);
    await tester.tap(find.text('CONCLUIR'));
    await tester.pumpAndSettle();
    expect(pago, isTrue);
  });

  testWidgets('recusado explica o motivo e deixa tentar outro cartão', (WidgetTester tester) async {
    bool? pago;
    bool outro = false;
    await abrir(tester, (BuildContext c) async {
      pago = await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async => resposta('RECUSADO', detalhe: 'cc_rejected_insufficient_amount')),
        onOutroCartao: () => outro = true,
      );
    });
    expect(find.text('Cartão não aprovado'), findsOneWidget);
    expect(find.textContaining('limite suficiente'), findsOneWidget);
    expect(find.textContaining('Pix agora'), findsNothing);
    await tester.tap(find.text('TENTAR OUTRO CARTÃO'));
    await tester.pumpAndSettle();
    expect(outro, isTrue);
    expect(pago, isFalse);
  });

  testWidgets('erro no cartão nunca repete a cobrança', (WidgetTester tester) async {
    int chamadas = 0;
    await abrir(tester, (BuildContext c) async {
      await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async {
          chamadas++;
          throw Exception('falha');
        }),
        onOutroCartao: () {},
      );
    });
    expect(find.text('TENTAR DE NOVO'), findsNothing);
    expect(find.text('FECHAR'), findsOneWidget);
    expect(chamadas, 1);
  });

  testWidgets('cartão pendente fica em análise, não vira expirado', (WidgetTester tester) async {
    await abrir(tester, (BuildContext c) async {
      await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async => resposta('PENDENTE')),
        onOutroCartao: () {},
      );
    });
    expect(find.text('Pagamento em análise'), findsOneWidget);
    expect(find.byIcon(PhosphorFill.creditCard), findsOneWidget);
    expect(find.byIcon(PhosphorFill.pixLogo), findsNothing);
  });

  testWidgets('com cartão na API pergunta; sem cartão ou com falha vai de Pix', (WidgetTester tester) async {
    FormaPagamento? forma;
    await abrir(tester, (BuildContext c) async {
      forma = await escolherFormaPagamento(
        context: c,
        consultar: () async => AppResponse(statusCode: 200, body: '{"cartao_credito": true}'),
      );
    });
    await tester.tap(find.text('Cartão de crédito'));
    await tester.pumpAndSettle();
    expect(forma, FormaPagamento.cartaoCredito);

    for (final Future<AppResponse> Function() consulta in <Future<AppResponse> Function()>[
      () async => AppResponse(statusCode: 200, body: '{"cartao_credito": false}'),
      () async => throw Exception('404'),
    ]) {
      forma = null;
      await abrir(tester, (BuildContext c) async {
        forma = await escolherFormaPagamento(context: c, consultar: consulta);
      });
      expect(forma, FormaPagamento.pix);
    }
  });

  testWidgets('débito negado no banco explica e oferece outro cartão', (WidgetTester tester) async {
    await abrir(tester, (BuildContext c) async {
      await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async => resposta('RECUSADO', detalhe: 'cc_rejected_3ds_challenge')),
        onOutroCartao: () {},
      );
    });
    expect(find.textContaining('O banco não confirmou'), findsOneWidget);
    expect(find.text('TENTAR OUTRO CARTÃO'), findsOneWidget);
  });

  testWidgets('débito esperando o banco não vira análise nem aprovado', (WidgetTester tester) async {
    await abrir(tester, (BuildContext c) async {
      await abrirPagamentoPix(
        context: c,
        descricao: 'Corte',
        valorPrevisto: 40,
        bloc: bloc(() async => resposta('PENDENTE', detalhe: 'pending_challenge')),
        onOutroCartao: () {},
      );
    });
    expect(find.text('Confirme no seu banco'), findsOneWidget);
    expect(find.text('USAR OUTRO CARTÃO'), findsOneWidget);
    expect(find.text('PAGAR NA HORA DO SERVIÇO'), findsOneWidget);
  });

  test('depois da autenticação espera o resultado pela API', () async {
    int consultas = 0;
    final PagamentoBloc b = PagamentoBloc(
      idAgendamento: 7,
      intervaloConsulta: const Duration(milliseconds: 10),
      iniciar: ({required int idAgendamento}) async => AppResponse(
        statusCode: 200,
        body:
            '{"id": 1, "status": "PENDENTE", "status_detalhe": "pending_challenge", '
            '"tipo_pagamento": "debit_card", "desafio": {"url": "https://banco", "creq": "abc"}}',
      ),
      consultar: ({required int idAgendamento}) async {
        consultas++;
        if (consultas == 1) {
          throw Exception('rede');
        }
        return consultas < 4 ? resposta('PENDENTE', detalhe: 'pending_challenge') : resposta('APROVADO');
      },
    );
    b.add(PagamentoIniciarEvent());
    await b.stream.firstWhere((PagamentoState s) => s.etapa == EtapaPagamento.autenticacao);
    expect(b.desafio?.creq, 'abc');
    b.add(PagamentoAutenticadoEvent());
    await b.stream
        .firstWhere((PagamentoState s) => s.etapa == EtapaPagamento.aprovado)
        .timeout(const Duration(seconds: 5));
    expect(consultas, 4);
    await b.close();
  });

  test('token de débito leva o tipo', () {
    expect(
      CartaoTokenModel.daPagina(<String, dynamic>{'token': 't', 'metodo': 'debvisa'}, debito: true)?.toJson(),
      <String, dynamic>{'token': 't', 'metodo': 'debvisa', 'tipo': 'debit_card'},
    );
  });

  test('token da página precisa do mínimo e não manda campos vazios', () {
    expect(CartaoTokenModel.daPagina(<String, dynamic>{'token': 't'}), isNull);
    expect(
      CartaoTokenModel.daPagina(<String, dynamic>{'token': 't', 'metodo': 'visa', 'emissor': null})?.toJson(),
      <String, dynamic>{'token': 't', 'metodo': 'visa'},
    );
  });
}
