package br.com.cortaro.cliente

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var canalLinks: MethodChannel? = null

    /** Link público que abriu o app fechado; entregue ao Dart uma vez (`linkInicial`). */
    private var linkInicial: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) {
            linkInicial = linkPublico(intent)
        }
        super.onCreate(savedInstanceState)
        criarCanalDeAvisos()
    }

    /**
     * Canal `razor/links_publicos`: link público da barbearia (Android App Links) e a folha de compartilhar do
     * sistema. O mesmo canal existe no iOS (AppDelegate.swift).
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        canalLinks = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "razor/links_publicos").apply {
            setMethodCallHandler { chamada, resultado ->
                when (chamada.method) {
                    "linkInicial" -> {
                        resultado.success(linkInicial)
                        linkInicial = null
                    }
                    "compartilhar" -> resultado.success(compartilhar(chamada.argument<String>("texto")))
                    else -> resultado.notImplemented()
                }
            }
        }
    }

    /** Link tocado com o app aberto (launchMode singleTop). */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = linkPublico(intent) ?: return
        canalLinks?.invokeMethod("abrirLink", mapOf("url" to link))
    }

    private fun linkPublico(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        if (uri.scheme != "https" || uri.host?.lowercase() != "www.cortaro.com.br") return null
        if (uri.path?.startsWith("/b/") != true) return null
        return uri.toString()
    }

    private fun compartilhar(texto: String?): Boolean {
        if (texto.isNullOrBlank()) return false
        val envio = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, texto)
        }
        return try {
            startActivity(Intent.createChooser(envio, "Compartilhar barbearia"))
            true
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Canal dos pushes do Razor (RAZ-11), o mesmo que a API manda em android.notification.channel_id.
     * Conteúdo privado na tela bloqueada: com bloqueio seguro aparece só que há um aviso do app.
     */
    private fun criarCanalDeAvisos() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val canal = NotificationChannel("razor_avisos", "Avisos do Razor", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Lembretes, confirmações e mudanças nos seus horários"
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
        }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(canal)
    }
}
