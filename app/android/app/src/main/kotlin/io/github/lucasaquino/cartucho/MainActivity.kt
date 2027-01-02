package io.github.lucasaquino.cartucho

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.util.concurrent.Executors

/** Además de la app, la carpeta de la copia automática: se elige y se escribe con el selector de Android. */
class MainActivity : FlutterActivity() {
    private var esperando: MethodChannel.Result? = null
    private val aparte = Executors.newSingleThreadExecutor()
    private val principal = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(motor: FlutterEngine) {
        super.configureFlutterEngine(motor)
        MethodChannel(motor.dartExecutor.binaryMessenger, "cartucho/copia").setMethodCallHandler { m, r ->
            when (m.method) {
                "elegir" -> elegir(r)
                "escribir" -> enOtroHilo(r) {
                    escribir(Uri.parse(m.argument("lugar")), m.argument<String>("archivo")?.let(Uri::parse), m.argument("nombre")!!, m.argument("bytes")!!)
                }
                else -> r.notImplemented()
            }
        }
    }

    private fun enOtroHilo(r: MethodChannel.Result, que: () -> Any?) = aparte.execute {
        try {
            val v = que()
            principal.post { r.success(v) }
        } catch (e: Exception) {
            principal.post { r.error("copia", e.toString(), null) }
        }
    }

    private fun elegir(r: MethodChannel.Result) {
        esperando?.success(null)
        esperando = r
        val documentos = DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", "primary:Documents")
        val pedido = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .addFlags(PERMISO or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            .putExtra(DocumentsContract.EXTRA_INITIAL_URI, documentos)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(pedido, ELEGIR)
        } catch (e: Exception) {
            esperando = null
            r.error("copia", e.toString(), null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(pedido: Int, resultado: Int, datos: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(pedido, resultado, datos)
        if (pedido != ELEGIR) return
        val r = esperando ?: return
        esperando = null
        val lugar = datos?.data
        if (resultado != Activity.RESULT_OK || lugar == null) return r.success(null)
        enOtroHilo(r) {
            // Para que siga valiendo al volver a abrir la app
            contentResolver.takePersistableUriPermission(lugar, PERMISO)
            mapOf("lugar" to lugar.toString(), "nombre" to nombre(raiz(lugar)))
        }
    }

    private fun raiz(lugar: Uri) = DocumentsContract.buildDocumentUriUsingTree(lugar, DocumentsContract.getTreeDocumentId(lugar))

    private fun nombre(u: Uri): String? =
        contentResolver.query(u, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }

    /** Devuelve dónde quedó. Si el archivo de antes ya no está, hace otro; nunca pisa uno ajeno. */
    private fun escribir(lugar: Uri, antes: Uri?, nombre: String, bytes: ByteArray): String {
        // Algunos lugares responden que no está con otra excepción
        val sigue = antes?.takeIf { try { nombre(it) != null } catch (_: Exception) { false } }
        val u = sigue
            ?: DocumentsContract.createDocument(contentResolver, raiz(lugar), "application/json", nombre)
            ?: throw FileNotFoundException(nombre)
        (contentResolver.openOutputStream(u, "wt") ?: throw FileNotFoundException(nombre)).use { it.write(bytes) }
        return u.toString()
    }

    override fun onDestroy() {
        aparte.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val ELEGIR = 7301
        const val PERMISO = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    }
}
