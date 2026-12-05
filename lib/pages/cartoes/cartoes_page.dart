import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/app_fonts.dart';
import 'package:app_razor/app_config/const/app_radius.dart';
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/functions/api_error.dart';
import 'package:app_razor/models/cartao_salvo_model.dart';
import 'package:app_razor/pages/cartoes/cartoes_service.dart';
import 'package:app_razor/pages/pagamento/formulario_cartao_page.dart';
import 'package:app_razor/widgets/app_elevated_button.dart';
import 'package:app_razor/widgets/app_error_razor.dart';
import 'package:app_razor/widgets/app_folha_modal.dart';
import 'package:app_razor/widgets/app_header_razor.dart';
import 'package:app_razor/widgets/app_loading.dart';
import 'package:app_razor/widgets/app_scaffold_razor.dart';
import 'package:flutter/material.dart';
import 'package:muller_package/muller_package.dart';

/// Cartões de crédito cadastrados: ver, adicionar e remover.
class CartoesPage extends StatefulWidget {
  const CartoesPage({
    super.key,
    this.listar = listarCartoes,
    this.cadastrar = cadastrarCartao,
    this.remover = removerCartao,
    this.abrirCadastro = abrirCadastroCartao,
  });

  final Future<List<CartaoSalvoModel>> Function() listar;
  final Future<void> Function(String token) cadastrar;
  final Future<void> Function(int id) remover;
  final Future<String?> Function(BuildContext context) abrirCadastro;

  @override
  State<CartoesPage> createState() => _CartoesPageState();
}

class _CartoesPageState extends State<CartoesPage> {
  /// A API não aceita mais que isso.
  static const int _limite = 5;

  List<CartaoSalvoModel> _cartoes = const <CartaoSalvoModel>[];
  ErrorModel? _erro;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final List<CartaoSalvoModel> cartoes = await widget.listar();
      if (mounted) {
        setState(() => _cartoes = cartoes);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _erro = errorModelFromApi(e));
      }
    } finally {
      if (mounted) {
        setState(() => _carregando = false);
      }
    }
  }

  Future<void> _adicionar() async {
    final String? token = await widget.abrirCadastro(context);
    if (token == null || !mounted) {
      return;
    }
    await _executar(() => widget.cadastrar(token), 'Cartão cadastrado');
  }

  Future<void> _remover(CartaoSalvoModel cartao) async {
    final bool? confirmou = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext modalContext) => FolhaModal(
        titulo: 'Remover cartão?',
        subtitulo:
            '${cartao.bandeira} final ${cartao.ultimosDigitos}. Você pode cadastrar de novo quando quiser.',
        icone: Phosphor.trash,
        corIcone: local.AppColors.danger,
        acoes: <Widget>[
          appElevatedButtonRazor(
            title: 'Remover',
            padding: 0,
            color: local.AppColors.danger,
            onTap: () => Navigator.of(modalContext).pop(true),
          ),
          appElevatedButtonRazorTransparent(
            title: 'Voltar',
            padding: 0,
            height: 50,
            onTap: () => Navigator.of(modalContext).pop(),
          ),
        ],
      ),
    );
    if (confirmou == true && mounted) {
      await _executar(() => widget.remover(cartao.id), 'Cartão removido');
    }
  }

  Future<void> _executar(Future<void> Function() acao, String sucesso) async {
    setState(() => _carregando = true);
    try {
      await acao();
      if (mounted) {
        showSnackbarSuccess(message: sucesso);
      }
    } catch (e) {
      if (mounted) {
        showSnackbarError(message: errorModelFromApi(e).mensagem);
      }
    }
    // Mesmo com erro (ex.: tempo esgotado), a lista mostra o que a API tem.
    if (mounted) {
      await _carregar();
    }
  }

  Widget _cartao(CartaoSalvoModel cartao) {
    return Container(
      key: Key('cartao_${cartao.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(
        color: AppEstilo.campoFundo,
        borderRadius: BorderRadius.circular(AppRadii.externo),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: local.AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadii.interno),
            ),
            child: Icon(
              Phosphor.creditCard,
              size: 21,
              color: local.AppColors.primary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${cartao.bandeira} •••• ${cartao.ultimosDigitos}',
                  style: TextStyle(
                    fontFamily: AppFonts.titulo,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: local.AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  cartao.vencido
                      ? 'Vencido em ${cartao.validade}'
                      : 'Crédito • validade ${cartao.validade}',
                  style: TextStyle(
                    fontFamily: AppFonts.family,
                    fontSize: 13,
                    color: cartao.vencido
                        ? local.AppColors.danger
                        : local.AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remover cartão',
            onPressed: () => _remover(cartao),
            icon: Icon(Phosphor.trash, size: 20, color: local.AppColors.danger),
          ),
        ],
      ),
    );
  }

  Widget _vazio() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: local.AppColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Phosphor.creditCard,
                size: 34,
                color: local.AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Nenhum cartão cadastrado',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.titulo,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: local.AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Cadastre um cartão de crédito e, na hora de pagar, informe só o CVV.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.family,
                fontSize: 14,
                height: 1.35,
                color: local.AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rodape() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              _cartoes.length >= _limite
                  ? 'Você chegou ao limite de $_limite cartões. Remova um para cadastrar outro.'
                  : 'Os dados do cartão ficam protegidos no Mercado Pago.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.family,
                fontSize: 12,
                color: local.AppColors.textSecondary,
              ),
            ),
            if (_cartoes.length < _limite) ...<Widget>[
              const SizedBox(height: 12),
              appElevatedButtonRazor(
                title: 'Adicionar cartão',
                padding: 0,
                width: double.infinity,
                onTap: _adicionar,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool pronto = !_carregando && _erro == null;
    return scaffoldRazor(
      title: 'Meus cartões',
      body: _carregando
          ? appLoadingRazor()
          : _erro != null
          ? appErrorRazor(_erro!, function: _carregar)
          : _cartoes.isEmpty
          ? _vazio()
          : ListView(
              padding: const EdgeInsets.all(20),
              children: _cartoes.map(_cartao).toList(),
            ),
      bottomNavigationBar: pronto ? _rodape() : null,
    );
  }
}
