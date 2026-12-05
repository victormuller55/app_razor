import 'dart:async';

import 'package:app_razor/functions/link_barbearia.dart';
import 'package:app_razor/models/barbearia_perfil_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('idDaBarbeariaNoLink', () {
    test('lê o id do fim do link público', () {
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/navalha-prime-12'), 12);
      expect(idDaBarbeariaNoLink('https://cortaro.com.br/b/navalha-prime-12/'), 12);
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/12?utm_source=whatsapp'), 12);
      // Nome antigo: continua abrindo a mesma barbearia.
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/nome-antigo-12'), 12);
    });

    test('recusa o que não é link de barbearia do Cortaro', () {
      expect(idDaBarbeariaNoLink(null), isNull);
      expect(idDaBarbeariaNoLink('http://www.cortaro.com.br/b/navalha-12'), isNull);
      expect(idDaBarbeariaNoLink('https://outro.com.br/b/navalha-12'), isNull);
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/privacidade.html'), isNull);
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/sem-numero'), isNull);
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/navalha-0'), isNull);
      expect(idDaBarbeariaNoLink('https://www.cortaro.com.br/b/a/12'), isNull);
      expect(idDaBarbeariaNoLink('razor://agendamento/12'), isNull);
    });
  });

  test('o link montado no app é igual ao da API', () {
    expect(
      linkPublicoBarbearia(12, 'Navalha Prime'),
      'https://www.cortaro.com.br/b/navalha-prime-12',
    );
    expect(
      linkPublicoBarbearia(7, '  Barbearia São João & Filhos!! '),
      'https://www.cortaro.com.br/b/barbearia-sao-joao-e-filhos-7',
    );
    expect(linkPublicoBarbearia(3, null), 'https://www.cortaro.com.br/b/3');
    expect(
      idDaBarbeariaNoLink(linkPublicoBarbearia(45, 'Ação & Corte')),
      45,
    );
  });

  test('texto de compartilhar leva o nome e o link', () {
    expect(
      textoCompartilharBarbearia('Navalha Prime', 'https://www.cortaro.com.br/b/navalha-prime-12'),
      'Agende seu horário na Navalha Prime pelo Cortaro: https://www.cortaro.com.br/b/navalha-prime-12',
    );
  });

  test('o perfil lê o link público da API', () {
    final BarbeariaPerfilModel perfil = BarbeariaPerfilModel.fromJson(<String, dynamic>{
      'id': 12,
      'nome': 'Navalha Prime',
      'link_publico': 'https://www.cortaro.com.br/b/navalha-prime-12',
    });
    expect(perfil.linkPublico, 'https://www.cortaro.com.br/b/navalha-prime-12');
  });

  group('LinksPublicos', () {
    test('link que abriu o app fechado é entregue uma vez', () async {
      final List<String> chamadas = <String>[];
      String? inicial = 'https://www.cortaro.com.br/b/navalha-prime-12';
      final LinksPublicos links = LinksPublicos.paraTeste(
        chamar: <T>(String metodo, [Object? argumentos]) async {
          chamadas.add(metodo);
          final String? valor = inicial;
          inicial = null;
          return valor as T?;
        },
      );

      expect(await links.retirarPendente(), 12);
      expect(await links.retirarPendente(), isNull);
      expect(chamadas, <String>['linkInicial', 'linkInicial']);
    });

    test('link que chega antes do login fica guardado; com o menu aberto vai direto', () async {
      final LinksPublicos links = LinksPublicos.paraTeste(
        chamar: <T>(String metodo, [Object? argumentos]) async => null,
      );

      links.receber('https://www.cortaro.com.br/b/navalha-prime-12');
      links.receber('https://www.cortaro.com.br/privacidade.html');
      expect(await links.retirarPendente(), 12);

      final List<int> abertos = <int>[];
      final StreamSubscription<int> sub = links.links.listen(abertos.add);
      links.receber('https://www.cortaro.com.br/b/outra-barbearia-30');
      await Future<void>.delayed(Duration.zero);
      expect(abertos, <int>[30]);
      expect(await links.retirarPendente(), isNull);
      await sub.cancel();
    });

    test('compartilhar usa a folha do sistema e avisa quando não deu', () async {
      Object? enviado;
      final LinksPublicos ok = LinksPublicos.paraTeste(
        chamar: <T>(String metodo, [Object? argumentos]) async {
          enviado = argumentos;
          return true as T?;
        },
      );
      expect(await ok.compartilhar('texto'), isTrue);
      expect(enviado, <String, dynamic>{'texto': 'texto'});

      final LinksPublicos falha = LinksPublicos.paraTeste(
        chamar: <T>(String metodo, [Object? argumentos]) async => throw Exception('sem canal'),
      );
      expect(await falha.compartilhar('texto'), isFalse);
    });
  });
}
