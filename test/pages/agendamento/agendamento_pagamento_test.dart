import 'dart:convert';
import 'dart:io';

import 'package:app_razor/pages/agendamento/agendamento_bloc.dart';
import 'package:app_razor/pages/agendamento/agendamento_event.dart';
import 'package:app_razor/pages/agendamento/agendamento_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muller_package/muller_package.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppResponse ok(Object body) =>
    AppResponse(statusCode: 200, body: jsonEncode(body));

void main() {
  // Com a fonte de teste (quadrados) os textos não cabem na tela.
  setUpAll(() async {
    const Map<String, List<String>> fontes = <String, List<String>>{
      'DMSans': <String>[
        'assets/fonts/DMSans-Regular.ttf',
        'assets/fonts/DMSans-Medium.ttf',
        'assets/fonts/DMSans-SemiBold.ttf',
        'assets/fonts/DMSans-Bold.ttf',
        'assets/fonts/DMSans-ExtraBold.ttf',
      ],
      'GoogleSans': <String>[
        'assets/fonts/DMSans-Regular.ttf',
        'assets/fonts/DMSans-Medium.ttf',
        'assets/fonts/DMSans-SemiBold.ttf',
        'assets/fonts/DMSans-Bold.ttf',
        'assets/fonts/DMSans-ExtraBold.ttf',
      ],
      'Manrope': <String>[
        'assets/fonts/Manrope-SemiBold.ttf',
        'assets/fonts/Manrope-Bold.ttf',
        'assets/fonts/Manrope-ExtraBold.ttf',
      ],
      'Phosphor': <String>[
        'assets/fonts/phosphor/Phosphor.ttf',
      ],
      'PhosphorFill': <String>[
        'assets/fonts/phosphor/Phosphor-Fill.ttf',
      ],
    };
    for (final MapEntry<String, List<String>> fonte in fontes.entries) {
      final FontLoader loader = FontLoader(fonte.key);
      for (final String arquivo in fonte.value) {
        loader.addFont(
          File(arquivo).readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
        );
      }
      await loader.load();
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  late int criados;

  /// Um serviço, um profissional (já escolhido) e um horário livre.
  Future<void> abrir(
    WidgetTester tester, {
    required bool? online,
    bool cartao = false,
  }) async {
    criados = 0;
    tester.view.physicalSize = const Size(390, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final AgendamentoBloc bloc = AgendamentoBloc(
      barbeariaId: 1,
      servicoId: 1,
      getContexto:
          ({required int idBarbearia, bool forceRefresh = false}) async =>
              ok(<String, dynamic>{
                'id_barbearia': 1,
                'pagamento_online': ?online,
                'cartao_credito': cartao,
                'cartao_debito': cartao,
                'servicos': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 1,
                    'nome': 'Corte',
                    'preco': 45,
                    'duracao_minutos': 40,
                  },
                ],
                'funcionarios': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 10,
                    'nome': 'Leandro',
                    'ids_servicos': <int>[1],
                  },
                ],
              }),
      getHorarios:
          ({
            required int idBarbearia,
            required int idFuncionarioBarbearia,
            required List<int> idsBarbeariaServico,
            required String data,
            List<int> ignorar = const <int>[],
            bool forceRefresh = false,
          }) async => ok(<String, dynamic>{
            'duracao_minutos': 40,
            'horarios': <Map<String, dynamic>>[
              <String, dynamic>{
                'hora_inicio': '09:00:00',
                'hora_fim': '09:40:00',
                'disponivel': true,
              },
            ],
          }),
      postAgendamento:
          ({
            required int idBarbearia,
            required int idFuncionarioBarbearia,
            required int idBarbeariaServico,
            required String dataAgendamento,
            required String horaInicio,
            String? observacao,
          }) async {
            criados++;
            return ok(<String, dynamic>{
              'id': 7,
              'status': 'AGENDADO',
              'pagamento_online': online,
            });
          },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AgendamentoPage(barbeariaId: 1, bloc: bloc),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    bloc.add(
      AgendamentoSelectDataEvent(
        idFuncionario: 10,
        data: DateTime.now().add(const Duration(days: 1)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('09:00').last);
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('só confirma depois de escolher como pagar', (
    WidgetTester tester,
  ) async {
    await abrir(tester, online: true, cartao: true);

    expect(find.text('Etapa 4 de 4'), findsOneWidget);
    await tester.tap(find.text('ESCOLHA COMO PAGAR'));
    await tester.pump();
    expect(criados, 0);

    await tester.tap(find.text('Pix'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('CONFIRMAR E PAGAR COM PIX'), findsOneWidget);
    await tester.tap(find.text('Cartão de débito'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('CONFIRMAR E PAGAR COM DÉBITO'), findsOneWidget);
    await tester.tap(find.text('Cartão de crédito'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('CONFIRMAR E PAGAR COM CARTÃO'), findsOneWidget);
    expect(find.text('Tudo pronto! Revise e confirme'), findsOneWidget);
  });

  testWidgets('na barbearia reserva e volta, sem folha nem cobrança', (
    WidgetTester tester,
  ) async {
    await abrir(tester, online: true);

    expect(find.text('Cartão de crédito'), findsNothing);
    await tester.tap(find.text('Na barbearia'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('CONFIRMAR AGENDAMENTO'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(criados, 1);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(AgendamentoPage), findsNothing);
  });

  testWidgets('com Pix vai direto para a tela do pagamento', (
    WidgetTester tester,
  ) async {
    await abrir(tester, online: true, cartao: true);

    await tester.tap(find.text('Pix'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('CONFIRMAR E PAGAR COM PIX'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(criados, 1);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Pagamento'), findsOneWidget);
  });

  testWidgets('API que não informa o pagamento: não afirma que é no local', (
    WidgetTester tester,
  ) async {
    await abrir(tester, online: null);

    expect(find.text('Como vai pagar?'), findsNothing);
    expect(find.textContaining('direto na barbearia'), findsNothing);
    expect(find.text('CONFIRMAR AGENDAMENTO'), findsOneWidget);
  });

  testWidgets('barbearia sem recebimento pelo app só avisa', (
    WidgetTester tester,
  ) async {
    await abrir(tester, online: false);

    expect(find.text('Como vai pagar?'), findsNothing);
    expect(find.textContaining('direto na barbearia'), findsOneWidget);
    expect(find.text('CONFIRMAR AGENDAMENTO'), findsOneWidget);
  });
}
