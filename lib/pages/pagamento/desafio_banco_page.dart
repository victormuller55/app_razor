import 'dart:async';
import 'dart:convert';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_endpoints.dart';
import 'package:app_razor/models/pagamento_model.dart';
import 'package:app_razor/widgets/app_error_razor.dart';
import 'package:app_razor/widgets/app_loading.dart';
import 'package:app_razor/widgets/app_scaffold_razor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Autenticação do débito na página do banco do cliente. Devolve true quando o banco terminou (aprovado ou
/// não: quem diz o resultado é a API) e false se o cliente voltar antes.
Future<bool> abrirDesafioBanco({
  required BuildContext context,
  required DesafioPagamento desafio,
}) async {
  final bool? concluido = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => _DesafioBancoPage(desafio: desafio),
    ),
  );
  return concluido ?? false;
}

class _DesafioBancoPage extends StatefulWidget {
  const _DesafioBancoPage({required this.desafio});

  final DesafioPagamento desafio;

  @override
  State<_DesafioBancoPage> createState() => _DesafioBancoPageState();
}

class _DesafioBancoPageState extends State<_DesafioBancoPage> {
  late final WebViewController _controller;
  Timer? _limite;
  bool _carregando = true;
  bool _erro = false;
  bool _concluido = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(local.AppColors.surface)
      ..addJavaScriptChannel('Cortaro', onMessageReceived: _aoReceber)
      ..setNavigationDelegate(
        NavigationDelegate(
          // A página principal é sempre a da API; a do banco fica no iframe.
          onNavigationRequest: (NavigationRequest pedido) =>
              !pedido.isMainFrame ||
                  pedido.url == AppEndpoints.endpointPaginaDesafio
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (WebResourceError erro) {
            if (erro.isForMainFrame ?? false) {
              _falhar();
            }
          },
          onHttpError: (HttpResponseError erro) {
            if (erro.request?.uri.toString() ==
                AppEndpoints.endpointPaginaDesafio) {
              _falhar();
            }
          },
        ),
      );
    unawaited(_preparar());
  }

  /// O banco costuma precisar de cookies dentro do iframe, que o Android bloqueia por padrão.
  Future<void> _preparar() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await (WebViewCookieManager().platform as AndroidWebViewCookieManager)
          .setAcceptThirdPartyCookies(
            _controller.platform as AndroidWebViewController,
            true,
          );
    }
    if (mounted) {
      _carregar();
    }
  }

  void _carregar() {
    _limite?.cancel();
    _limite = Timer(const Duration(seconds: 30), () {
      if (_carregando) {
        _falhar();
      }
    });
    setState(() {
      _carregando = true;
      _erro = false;
    });
    unawaited(
      _controller.loadRequest(Uri.parse(AppEndpoints.endpointPaginaDesafio)),
    );
  }

  void _falhar() {
    if (mounted && !_concluido) {
      setState(() {
        _erro = true;
        _carregando = false;
      });
    }
  }

  Future<void> _aoReceber(JavaScriptMessage mensagem) async {
    if (!mounted || _concluido) {
      return;
    }
    final Map<String, dynamic> dados;
    try {
      dados = jsonDecode(mensagem.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (dados['tipo']) {
      case 'carregado':
        final String parametros = jsonEncode(<String, String>{
          'url': widget.desafio.url,
          'creq': widget.desafio.creq,
        });
        await _controller.runJavaScript('iniciarDesafio($parametros)');
      case 'pronto':
        setState(() => _carregando = false);
      case 'concluido':
        _concluido = true;
        Navigator.of(context).pop(true);
      case 'erro':
        _falhar();
    }
  }

  @override
  void dispose() {
    _limite?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return scaffoldRazor(
      title: 'Confirme no seu banco',
      body: _erro
          ? appErrorRazor(
              ErrorModel(
                erro: 'Não foi possível abrir a página do banco',
                mensagem: 'Confira sua conexão e tente de novo.',
              ),
              function: _carregar,
            )
          : Stack(
              children: <Widget>[
                WebViewWidget(controller: _controller),
                if (_carregando)
                  ColoredBox(
                    color: local.AppColors.surface,
                    child: Center(child: appLoadingRazor()),
                  ),
              ],
            ),
    );
  }
}
