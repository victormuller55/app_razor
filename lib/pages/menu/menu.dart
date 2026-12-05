import 'dart:async';

import 'package:app_razor/app_config/const/app_colors.dart' as local;
import 'package:app_razor/app_config/const/phosphor_icons.dart';
import 'package:app_razor/functions/agendamentos_atualizados.dart';
import 'package:app_razor/functions/aviso_avaliacao.dart';
import 'package:app_razor/functions/lembrete_agendamento.dart';
import 'package:app_razor/functions/link_barbearia.dart';
import 'package:app_razor/functions/push_notificacoes.dart';
import 'package:app_razor/models/agendamento_model.dart';
import 'package:app_razor/pages/agendamentos/widgets/avaliar_servico_modal.dart';
import 'package:app_razor/pages/agendamentos/widgets/qr_confirmacao_modal.dart';
import 'package:app_razor/pages/agendamentos/agendamentos_page.dart';
import 'package:app_razor/pages/agendamentos/agendamentos_service.dart';
import 'package:app_razor/pages/barbearia_perfil/barbearia_perfil_page.dart';
import 'package:app_razor/pages/barbearias/barbearias_page.dart';
import 'package:app_razor/pages/home/home_page.dart';
import 'package:app_razor/pages/menu/aviso_chegada.dart';
import 'package:app_razor/pages/menu/widgets/menu_barra_android.dart';
import 'package:app_razor/pages/perfil/perfil_page.dart';
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class MenuConst {
  static int currentIndex = 0;
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final List<Widget> _screens;
  final AvisosAtendimento _avisos = AvisosAtendimento();
  late final AvisoChegada _avisoChegada = AvisoChegada(
    contexto: () => mounted ? context : null,
  );
  StreamSubscription<LinkAtividade>? _linksAtividade;
  StreamSubscription<int>? _linksBarbearia;

  /// 0 = barra visível; 1 = barra fora da tela. A home controla ao expandir o mapa.
  final ValueNotifier<double> _ocultarBarra = ValueNotifier<double>(0);

  bool get _iosNativo => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  void _selectAba(int index) {
    setState(() {
      MenuConst.currentIndex = index;
    });
  }

  void _openAbaPerfil() {
    _selectAba(3);
  }

  @override
  void initState() {
    super.initState();
    MenuConst.currentIndex = 0;
    LembreteAgendamento.instance.iniciar();
    // Depois do primeiro quadro: o aviso abre por cima do menu já montado.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avisos.iniciar();
      _ouvirLinksDaAtividade();
      _ouvirLinksDeBarbearia();
      // Perto da barbearia, na hora do agendamento: "Você chegou à barbearia?" (alternativa ao QR Code).
      _avisoChegada.iniciar();
      unawaited(
        PushNotificacoes.instance.iniciarSessao(
          aoReceber: _aoReceberPush,
          aoTocar: _aoTocarPush,
        ),
      );
    });
    _screens = <Widget>[
      HomePage(onOpenPerfil: _openAbaPerfil, ocultarBarra: _ocultarBarra),
      const BarbeariasPage(),
      const AgendamentosPage(),
      const PerfilPage(),
    ];
  }

  @override
  void dispose() {
    LembreteAgendamento.instance.parar();
    unawaited(_linksAtividade?.cancel());
    unawaited(_linksBarbearia?.cancel());
    _avisos.parar();
    _avisoChegada.parar();
    _ocultarBarra.dispose();
    unawaited(PushNotificacoes.instance.encerrarSessao());
    super.dispose();
  }

  /// Push com o app aberto: o banner do sistema não aparece; o aviso vem da API como os demais.
  void _aoReceberPush(Map<String, dynamic> dados) {
    unawaited(_avisos.verificar());
  }

  /// Toque no push (app em segundo plano ou fechado).
  void _aoTocarPush(Map<String, dynamic> dados) {
    if (!mounted) {
      return;
    }
    switch (destinoDoAviso(dados)) {
      case DestinoAviso.avisoNaTela:
        unawaited(_avisos.verificar());
      case DestinoAviso.agendamentos:
        _selectAba(2);
        avisarAgendamentosAtualizados();
        final int? id = idNotificacaoDoAviso(dados);
        if (id != null) {
          unawaited(_marcarLida(id));
        }
      case DestinoAviso.inicio:
        unawaited(_avisos.verificar());
    }
  }

  /// Toques na Live Activity, com o app aberto ou o link que abriu o app fechado.
  void _ouvirLinksDaAtividade() {
    _linksAtividade = LembreteAgendamento.instance.links.listen(
      (LinkAtividade link) => unawaited(_abrirLinkDaAtividade(link)),
    );
    unawaited(
      LembreteAgendamento.instance.linkPendente().then((LinkAtividade? link) {
        if (link != null) {
          unawaited(_abrirLinkDaAtividade(link));
        }
      }),
    );
  }

  /// Link público de uma barbearia (www.cortaro.com.br/b/...): abre o perfil dela. Vale o link tocado com o app
  /// aberto, o que abriu o app fechado e o que chegou antes do login.
  void _ouvirLinksDeBarbearia() {
    _linksBarbearia = LinksPublicos.instance.links.listen(_abrirBarbeariaDoLink);
    unawaited(
      LinksPublicos.instance.retirarPendente().then((int? id) {
        if (id != null) {
          _abrirBarbeariaDoLink(id);
        }
      }),
    );
  }

  void _abrirBarbeariaDoLink(int id) {
    if (!mounted) {
      return;
    }
    openBarbeariaPerfil(barbeariaId: id);
  }

  /// Abre a agenda e, conforme a situação atual na API, o QR Code ou a avaliação. Chegar a hora não confirma
  /// nada: o QR só aparece para quem ainda aguarda, e quem confirma é a barbearia ao ler o código (ou o próprio
  /// cliente, perto da barbearia, pelo aviso de chegada ou pelo botão no card). Confirmado,
  /// cancelado ou já avaliado ficam só na agenda, que mostra a situação.
  Future<void> _abrirLinkDaAtividade(LinkAtividade link) async {
    if (!mounted) {
      return;
    }
    _selectAba(2);
    avisarAgendamentosAtualizados();
    if (link.acao == AcaoLink.abrir) {
      return;
    }

    final AgendamentoModel? item = await LembreteAgendamento.instance.buscar(
      link.idAgendamento,
    );
    if (!mounted || item == null) {
      return;
    }
    switch (link.acao) {
      case AcaoLink.qrCode:
        if (item.aguardando && item.codigoQr != null) {
          showQrConfirmacaoModal(context: context, agendamento: item);
        }
      case AcaoLink.avaliar:
        if (item.podeAvaliar) {
          final bool? enviou = await showAvaliarServicoModal(
            context: context,
            agendamento: item,
          );
          if (enviou == true) {
            avisarAgendamentosAtualizados();
          }
        }
      case AcaoLink.abrir:
        break;
    }
  }

  Future<void> _marcarLida(int id) async {
    try {
      await marcarNotificacaoLida(id: id);
    } catch (_) {}
  }

  static const List<MenuBarraItem> _itensAndroid = <MenuBarraItem>[
    MenuBarraItem(
      label: 'Início',
      icon: Phosphor.house,
      iconSelecionado: PhosphorFill.house,
    ),
    MenuBarraItem(
      label: 'Barbearias',
      icon: Phosphor.storefront,
      iconSelecionado: PhosphorFill.storefront,
    ),
    MenuBarraItem(
      label: 'Agenda',
      icon: Phosphor.calendarBlank,
      iconSelecionado: PhosphorFill.calendarBlank,
    ),
    MenuBarraItem(
      label: 'Perfil',
      icon: Phosphor.user,
      iconSelecionado: PhosphorFill.user,
    ),
  ];

  Widget _barraNavegacaoAndroid() {
    return MenuBarraAndroid(
      itens: _itensAndroid,
      indiceAtual: MenuConst.currentIndex,
      onSelecionar: _selectAba,
    );
  }

  /// A barra nativa de vidro não redesenha ao mudar o tema com o app aberto, então troca a view inteira
  /// (a chave muda com o tema) e já nasce com o brilho certo pelo CupertinoTheme.
  Widget _barraNavegacaoIos() {
    final bool escuro = local.AppColors.escuro;

    return CupertinoTheme(
      data: CupertinoThemeData(
        brightness: escuro ? Brightness.dark : Brightness.light,
      ),
      child: _tabBarIos(escuro),
    );
  }

  Widget _tabBarIos(bool escuro) {
    return CNTabBar(
      key: ValueKey<bool>(escuro),
      currentIndex: MenuConst.currentIndex,
      onTap: _selectAba,
      tint: local.AppColors.primary,
      iconSize: 18,
      items: const <CNTabBarItem>[
        CNTabBarItem(
          label: 'Início',
          icon: CNSymbol('house'),
          activeIcon: CNSymbol('house.fill'),
        ),
        CNTabBarItem(
          label: 'Barbearias',
          icon: CNSymbol('storefront'),
          activeIcon: CNSymbol('storefront.fill'),
        ),
        CNTabBarItem(
          label: 'Agenda',
          icon: CNSymbol('calendar'),
          activeIcon: CNSymbol('calendar'),
        ),
        CNTabBarItem(
          label: 'Perfil',
          icon: CNSymbol('person'),
          activeIcon: CNSymbol('person.fill'),
        ),
      ],
    );
  }

  /// Barra que desce e some junto com a folha da home quando o mapa se expande.
  Widget _barraOcultavel(Widget barra, {required bool encolher}) {
    return ValueListenableBuilder<double>(
      valueListenable: _ocultarBarra,
      child: barra,
      builder: (BuildContext context, double t, Widget? barra) {
        final Widget descendo = FractionalTranslation(
          translation: Offset(0, t),
          child: Opacity(opacity: 1 - t, child: barra),
        );

        if (!encolher) {
          return IgnorePointer(ignoring: t > 0, child: descendo);
        }

        // No Android a barra é do Scaffold: encolhe a altura junto para o corpo ocupar o espaço dela.
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - t,
            child: IgnorePointer(ignoring: t > 0, child: descendo),
          ),
        );
      },
    );
  }

  Widget _bodyTela() {
    return IndexedStack(index: MenuConst.currentIndex, children: _screens);
  }

  @override
  Widget build(BuildContext context) {
    if (_iosNativo) {
      return PopScope(
        canPop: false,
        // A barra de vidro fica por cima do corpo (extendBody), mas como barra do Scaffold: as abas recebem
        // a altura dela no padding de baixo e as snackbars aparecem acima dela.
        child: Scaffold(
          backgroundColor: local.AppColors.background,
          extendBody: true,
          body: _bodyTela(),
          bottomNavigationBar: _barraOcultavel(
            _barraNavegacaoIos(),
            encolher: false,
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: local.AppColors.background,
        body: _bodyTela(),
        bottomNavigationBar: _barraOcultavel(
          _barraNavegacaoAndroid(),
          encolher: true,
        ),
      ),
    );
  }
}
