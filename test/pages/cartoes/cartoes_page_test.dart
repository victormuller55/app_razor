import 'dart:io';

import 'package:app_razor/models/cartao_salvo_model.dart';
import 'package:app_razor/pages/cartoes/cartoes_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muller_package/muller_package.dart';

void main() {
  setUpAll(() async {
    const Map<String, String> fontes = <String, String>{
      'DMSans': 'assets/fonts/DMSans-Regular.ttf',
      'GoogleSans': 'assets/fonts/DMSans-Regular.ttf',
      'Manrope': 'assets/fonts/Manrope-Bold.ttf',
      'Phosphor': 'assets/fonts/phosphor/Phosphor.ttf',
    };
    for (final MapEntry<String, String> fonte in fontes.entries) {
      final FontLoader loader = FontLoader(fonte.key)
        ..addFont(
          File(fonte.value).readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
        );
      await loader.load();
    }
  });

  CartaoSalvoModel cartao(int id, String metodo, String fim, {bool vencido = false}) =>
      CartaoSalvoModel.fromJson(<String, dynamic>{
        'id': id,
        'referencia': 'ref-$id',
        'metodo': metodo,
        'ultimos_digitos': fim,
        'mes_validade': 8,
        'ano_validade': vencido ? 2024 : 2030,
        'vencido': vencido,
      });

  Future<void> abrir(
    WidgetTester tester, {
    required Future<List<CartaoSalvoModel>> Function() listar,
    Future<void> Function(String)? cadastrar,
    Future<void> Function(int)? remover,
    String? token,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: AppContext.navigatorKey,
        home: CartoesPage(
          listar: listar,
          cadastrar: cadastrar ?? (_) async {},
          remover: remover ?? (_) async {},
          abrirCadastro: (_) async => token,
        ),
      ),
    );
    // O contexto do pacote é estático e ficaria preso ao do teste anterior.
    AppContext.context = AppContext.navigatorKey.currentContext!;
    await tester.pumpAndSettle();
  }

  testWidgets('vazia, cadastra o cartão e mostra na lista', (
    WidgetTester tester,
  ) async {
    final List<CartaoSalvoModel> cartoes = <CartaoSalvoModel>[];
    String? enviado;
    await abrir(
      tester,
      listar: () async => cartoes.toList(),
      cadastrar: (String token) async {
        enviado = token;
        cartoes.add(cartao(1, 'visa', '4242'));
      },
      token: 'tok',
    );
    expect(find.text('Nenhum cartão cadastrado'), findsOneWidget);

    await tester.tap(find.text('ADICIONAR CARTÃO'));
    await tester.pumpAndSettle();

    expect(enviado, 'tok');
    expect(find.text('Visa •••• 4242'), findsOneWidget);
    expect(find.text('Crédito • validade 08/30'), findsOneWidget);
  });

  testWidgets('voltar do formulário não cadastra', (WidgetTester tester) async {
    bool cadastrou = false;
    await abrir(
      tester,
      listar: () async => <CartaoSalvoModel>[],
      cadastrar: (_) async => cadastrou = true,
    );
    await tester.tap(find.text('ADICIONAR CARTÃO'));
    await tester.pumpAndSettle();
    expect(cadastrou, isFalse);
  });

  testWidgets('só remove depois de confirmar', (WidgetTester tester) async {
    final List<CartaoSalvoModel> cartoes = <CartaoSalvoModel>[
      cartao(1, 'master', '5454'),
      cartao(2, 'visa', '1111', vencido: true),
    ];
    await abrir(
      tester,
      listar: () async => cartoes.toList(),
      remover: (int id) async =>
          cartoes.removeWhere((CartaoSalvoModel c) => c.id == id),
    );
    expect(find.text('Vencido em 08/24'), findsOneWidget);

    await tester.tap(find.byTooltip('Remover cartão').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('VOLTAR'));
    await tester.pumpAndSettle();
    expect(find.text('Mastercard •••• 5454'), findsOneWidget);

    await tester.tap(find.byTooltip('Remover cartão').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('REMOVER'));
    await tester.pumpAndSettle();
    expect(find.text('Mastercard •••• 5454'), findsNothing);
    expect(find.text('Visa •••• 1111'), findsOneWidget);
  });

  testWidgets('no limite não oferece outro cadastro', (
    WidgetTester tester,
  ) async {
    await abrir(
      tester,
      listar: () async => <CartaoSalvoModel>[
        for (int i = 0; i < 5; i++) cartao(i, 'elo', '636$i'),
      ],
    );
    expect(find.text('ADICIONAR CARTÃO'), findsNothing);
    expect(find.textContaining('limite de 5 cartões'), findsOneWidget);
  });

  testWidgets('erro ao listar permite tentar de novo', (
    WidgetTester tester,
  ) async {
    await abrir(
      tester,
      listar: () async =>
          throw ApiException(AppResponse(statusCode: 500, body: '{}')),
    );
    expect(find.text('Nenhum cartão cadastrado'), findsNothing);
    expect(find.text('ADICIONAR CARTÃO'), findsNothing);
  });
}
