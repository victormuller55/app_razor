import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Endereço base do link público da barbearia. A API manda o link pronto (`link_publico`); este é só o
/// reserva quando a resposta não trouxer.
const String urlBaseLinkBarbearia = 'https://www.cortaro.com.br/b/';

const Set<String> _hostsDoLink = <String>{'www.cortaro.com.br', 'cortaro.com.br'};
final RegExp _idNoFim = RegExp(r'^(?:[a-z0-9]+(?:-[a-z0-9]+)*-)?([1-9][0-9]{0,17})$');

/// Id da barbearia num link público (`https://www.cortaro.com.br/b/navalha-prime-12` → 12). O nome no link é
/// só para leitura: vale o id do fim, então o link continua abrindo a barbearia mesmo se ela mudar de nome.
int? idDaBarbeariaNoLink(String? url) {
  final Uri? uri = url == null ? null : Uri.tryParse(url.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      !_hostsDoLink.contains(uri.host.toLowerCase())) {
    return null;
  }
  final List<String> partes = uri.pathSegments
      .where((String p) => p.isNotEmpty)
      .toList();
  if (partes.length != 2 || partes.first != 'b') {
    return null;
  }
  final RegExpMatch? match = _idNoFim.firstMatch(partes[1].toLowerCase());
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// "Navalha Prime" (id 12) → `https://www.cortaro.com.br/b/navalha-prime-12`, igual à API.
String linkPublicoBarbearia(int id, String? nome) {
  const String comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const String semAcento = 'aaaaaeeeeiiiiooooouuuucn';
  final StringBuffer texto = StringBuffer();
  for (final String letra in (nome ?? '').toLowerCase().replaceAll('&', ' e ').split('')) {
    final int i = comAcento.indexOf(letra);
    texto.write(i >= 0 ? semAcento[i] : letra);
  }
  String slug = texto
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.length > 60) {
    slug = slug.substring(0, 60).replaceAll(RegExp(r'-+$'), '');
  }
  return '$urlBaseLinkBarbearia${slug.isEmpty ? '$id' : '$slug-$id'}';
}

/// Texto enviado ao compartilhar a barbearia.
String textoCompartilharBarbearia(String? nome, String link) {
  final String quem = (nome ?? '').trim().isEmpty ? 'esta barbearia' : nome!.trim();
  return 'Agende seu horário na $quem pelo Cortaro: $link';
}

typedef ChamadaNativa = Future<T?> Function<T>(String metodo, [Object? argumentos]);

/// Links públicos das barbearias (Android App Links e iOS Universal Links) e o compartilhamento pelo sistema.
///
/// Canal `razor/links_publicos` (MainActivity.kt e AppDelegate.swift):
/// - `linkInicial`: link que abriu o app fechado, entregue uma vez;
/// - `compartilhar` `{ "texto": ... }`: abre a folha de compartilhar do sistema (WhatsApp, Instagram e outros);
/// - do sistema para o Dart, `abrirLink` `{ "url": ... }` com o app aberto.
///
/// O link que chega sem ninguém ouvindo (ex.: na tela de entrada, antes do login) fica guardado e é aberto
/// quando o menu montar.
class LinksPublicos {
  LinksPublicos._({ChamadaNativa? chamar, bool? suportado})
    : _chamarNativo = chamar,
      _suportadoForcado = suportado;

  static final LinksPublicos instance = LinksPublicos._();

  /// Para os testes: sem canal nativo.
  @visibleForTesting
  factory LinksPublicos.paraTeste({required ChamadaNativa chamar}) =>
      LinksPublicos._(chamar: chamar, suportado: true);

  static const MethodChannel _canal = MethodChannel('razor/links_publicos');

  final ChamadaNativa? _chamarNativo;
  final bool? _suportadoForcado;
  final StreamController<int> _links = StreamController<int>.broadcast();
  int? _pendente;
  bool _iniciado = false;

  bool get _suportado =>
      _suportadoForcado ??
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS));

  /// Ids de barbearias dos links abertos com o app aberto.
  Stream<int> get links => _links.stream;

  Future<T?> _chamar<T>(String metodo, [Object? argumentos]) {
    final ChamadaNativa? chamar = _chamarNativo;
    if (chamar != null) {
      return chamar<T>(metodo, argumentos);
    }
    return _canal.invokeMethod<T>(metodo, argumentos);
  }

  /// Na abertura do app, antes do login: os links abertos com o app aberto passam a chegar.
  void iniciar() {
    if (!_suportado || _iniciado) {
      return;
    }
    _iniciado = true;
    if (_chamarNativo == null) {
      _canal.setMethodCallHandler((MethodCall chamada) async {
        if (chamada.method == 'abrirLink') {
          final Object? argumentos = chamada.arguments;
          receber(argumentos is Map ? argumentos['url'] as String? : null);
        }
      });
    }
  }

  /// Link aberto com o app aberto: vai para quem ouve (o menu) ou fica guardado para depois do login.
  @visibleForTesting
  void receber(String? url) {
    final int? id = idDaBarbeariaNoLink(url);
    if (id == null) {
      return;
    }
    if (_links.hasListener) {
      _links.add(id);
    } else {
      _pendente = id;
    }
  }

  /// Barbearia do link que ainda não foi aberto (o que abriu o app fechado ou chegou antes do login).
  Future<int?> retirarPendente() async {
    final int? guardado = _pendente;
    _pendente = null;
    if (guardado != null) {
      return guardado;
    }
    if (!_suportado) {
      return null;
    }
    try {
      return idDaBarbeariaNoLink(await _chamar<String>('linkInicial'));
    } catch (_) {
      return null;
    }
  }

  /// Abre a folha de compartilhar do sistema. Falso quando não deu (quem chama copia o link).
  Future<bool> compartilhar(String texto) async {
    if (!_suportado) {
      return false;
    }
    try {
      return await _chamar<bool>('compartilhar', <String, dynamic>{
            'texto': texto,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
