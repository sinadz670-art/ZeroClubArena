package ir.zeroclub.arena

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "arena/export")
            .setMethodCallHandler { call, result ->
                if (call.method != "share") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val name = call.arguments as String
                    require(Regex("Arena-[0-9]+[.](png|pdf)").matches(name))
                    val file = File(cacheDir, "brackets/$name")
                    val uri = FileProvider.getUriForFile(this, "$packageName.brackets", file)
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = if (name.endsWith(".png")) "image/png" else "application/pdf"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(send, "خروجی برکت"))
                    result.success(null)
                } catch (error: Exception) {
                    result.error("share", error.message, null)
                }
            }
    }
}
