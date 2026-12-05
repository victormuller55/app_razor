import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyCBZS_CCJuKJ2oraOtG_llZg3a1nUl556k")
    // Antes do Flutter: o iOS pode abrir o app em segundo plano só para entregar o token de uma atividade
    // que o servidor iniciou por push.
    TokensAtividade.shared.iniciar()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LembreteAgendamentoPlugin") {
      LembreteAgendamentoPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LinksPublicosPlugin") {
      LinksPublicosPlugin.register(with: registrar)
    }
  }
}

/// Link público da barbearia (`https://www.cortaro.com.br/b/{slug}`, iOS Universal Links) e a folha de
/// compartilhar do sistema. O mesmo canal existe no Android (MainActivity.kt).
///
/// Canal `razor/links_publicos`:
/// - `linkInicial`: link que abriu o app fechado, entregue uma vez;
/// - `compartilhar` `{ "texto": ... }`: abre a folha de compartilhar (WhatsApp, Instagram e outros);
/// - do iOS para o Dart, `abrirLink` `{ "url": ... }` com o app aberto.
final class LinksPublicosPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private var canal: FlutterMethodChannel?
  private var linkInicial: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "razor/links_publicos", binaryMessenger: registrar.messenger())
    let plugin = LinksPublicosPlugin()
    plugin.canal = canal
    registrar.addMethodCallDelegate(plugin, channel: canal)
    registrar.addSceneDelegate(plugin)
  }

  /// App aberto pelo link estando fechado.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    let atividade = connectionOptions?.userActivities.first { $0.activityType == NSUserActivityTypeBrowsingWeb }
    if let url = atividade?.webpageURL, Self.ehLinkPublico(url) {
      linkInicial = url.absoluteString
    }
    // Não consome a conexão: os outros plugins seguem recebendo.
    return false
  }

  /// Link tocado com o app aberto ou em segundo plano.
  func scene(_ scene: UIScene, continue userActivity: NSUserActivity) -> Bool {
    guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
          let url = userActivity.webpageURL,
          Self.ehLinkPublico(url) else {
      return false
    }
    canal?.invokeMethod("abrirLink", arguments: ["url": url.absoluteString])
    return true
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "linkInicial":
      result(linkInicial)
      linkInicial = nil
    case "compartilhar":
      let texto = (call.arguments as? [String: Any])?["texto"] as? String
      result(Self.compartilhar(texto))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  static func ehLinkPublico(_ url: URL) -> Bool {
    guard url.scheme == "https", url.host?.lowercased() == "www.cortaro.com.br" else {
      return false
    }
    return url.path.hasPrefix("/b/")
  }

  private static func compartilhar(_ texto: String?) -> Bool {
    guard let texto, !texto.isEmpty, var topo = UIApplication.shared.connectedScenes
      .compactMap({ ($0 as? UIWindowScene)?.windows.first(where: \.isKeyWindow) })
      .first?.rootViewController else {
      return false
    }
    while let apresentado = topo.presentedViewController {
      topo = apresentado
    }
    let folha = UIActivityViewController(activityItems: [texto], applicationActivities: nil)
    // iPad: a folha abre como popover e precisa de uma âncora.
    if let popover = folha.popoverPresentationController {
      popover.sourceView = topo.view
      popover.sourceRect = CGRect(x: topo.view.bounds.midX, y: topo.view.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    topo.present(folha, animated: true)
    return true
  }
}
