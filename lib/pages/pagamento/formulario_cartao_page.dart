import 'dart:async';
import 'dart:convert';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_endpoints.dart';
import 'package:app_razor/functions/local_storage.dart';
import 'package:app_razor/models/cartao_salvo_model.dart';
import 'package:app_razor/models/cartao_token_model.dart';
import 'package:app_razor/pages/cartoes/cartoes_service.dart';
import 'package:app_razor/widgets/app_error_razor.dart';
import 'package:app_razor/widgets/app_loading.dart';
import 'package:app_razor/widgets/app_scaffold_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Formulário do cartão (Mercado Pago) numa WebView. O número e o CVV ficam nos campos do Mercado Pago:
/// o app só recebe o token de uso único. Devolve null se o cliente voltar.
Future<CartaoTokenModel?> abrirFormularioCartao({
  required BuildContext context,
  required double? valor,
  bool debito = false,
}) {
  return Navigator.of(context).push<CartaoTokenModel>(
    MaterialPageRoute<CartaoTokenModel>(
      fullscreenDialog: true,
      builder: (_) => _FormularioCartaoPage(valor: valor ?? 0, debito: debito),
    ),
  );
}

/// Cadastro de cartão no perfil (sem cobrança). Devolve o token de uso único, ou null se o cliente voltar.
Future<String?> abrirCadastroCartao(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (_) => const _FormularioCartaoPage(
        valor: 0,
        debito: false,
        cadastro: true,
      ),
    ),
  );
}

class _FormularioCartaoPage extends StatefulWidget {
  const _FormularioCartaoPage({
    required this.valor,
    required this.debito,
    this.cadastro = false,
  });

  /// Só aparece no formulário; quem define o valor cobrado é a API.
  final double valor;
  final bool debito;
  final bool cadastro;

  @override
  State<_FormularioCartaoPage> createState() => _FormularioCartaoPageState();
}

class _FormularioCartaoPageState extends State<_FormularioCartaoPage> {
  late final WebViewController _controller;
  late final String _pagina = widget.cadastro
      ? AppEndpoints.endpointPaginaCadastroCartao
      : AppEndpoints.endpointPaginaCartao;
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
          // A página principal é sempre a da API; os campos do Mercado Pago são iframes.
          onNavigationRequest: (NavigationRequest pedido) =>
              !pedido.isMainFrame ||
                  pedido.url == _pagina
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (WebResourceError erro) {
            if (erro.isForMainFrame ?? false) {
              _falhar();
            }
          },
          onHttpError: (HttpResponseError erro) {
            if (erro.request?.uri.toString() == _pagina) {
              _falhar();
            }
          },
        ),
      );
    _carregar();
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
      _controller.loadRequest(Uri.parse(_pagina)),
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
        final String? email = (await getLocalUserModel()).email;
        final List<CartaoSalvoModel> cartoes = await _cartoesSalvos();
        if (!mounted) {
          return;
        }
        final String parametros = jsonEncode(<String, dynamic>{
          'valor': widget.valor,
          'email': email,
          'escuro': local.AppColors.escuro,
          'debito': widget.debito,
          'cartoes': <Map<String, dynamic>>[
            for (final CartaoSalvoModel c in cartoes) c.paraFormulario(),
          ],
        });
        await _controller.runJavaScript('iniciarCartao($parametros)');
      case 'pronto':
        setState(() => _carregando = false);
      case 'cadastro':
        final String token = dados['token']?.toString().trim() ?? '';
        if (!widget.cadastro || token.isEmpty) {
          _falhar();
          return;
        }
        _concluido = true;
        Navigator.of(context).pop(token);
      case 'cartao':
        if (widget.cadastro) {
          return;
        }
        final CartaoTokenModel? cartao = CartaoTokenModel.daPagina(
          dados,
          debito: widget.debito,
        );
        if (cartao == null) {
          _falhar();
          return;
        }
        _concluido = true;
        Navigator.of(context).pop(cartao);
      case 'erro':
        _falhar();
    }
  }

  /// Cartões do perfil para oferecer no crédito. Se a lista falhar, o formulário abre normalmente.
  Future<List<CartaoSalvoModel>> _cartoesSalvos() async {
    if (widget.cadastro || widget.debito) {
      return const <CartaoSalvoModel>[];
    }
    try {
      return (await listarCartoes().timeout(const Duration(seconds: 5)))
          .where((CartaoSalvoModel c) => !c.vencido)
          .toList();
    } catch (_) {
      return const <CartaoSalvoModel>[];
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
      title: widget.cadastro
          ? 'Cadastrar cartão'
          : widget.debito
          ? 'Cartão de débito' : 'Cartão de crédito',
      body: _erro
          ? appErrorRazor(
              ErrorModel(
                erro: 'Não foi possível abrir o formulário',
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
