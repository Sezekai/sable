// Add to the app's MainActivity (android/app/src/main/kotlin/.../MainActivity.kt). Kit 1.
// It opens Android's installer for the APK app_updater.dart downloaded.
//
// Also needed:
//   AndroidManifest.xml:
//     <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
//     inside <application>:
//     <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.updates"
//               android:exported="false" android:grantUriPermissions="true">
//         <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/update_files" />
//     </provider>
//   res/xml/update_files.xml (in this folder)
//   build.gradle.kts dependencies: implementation("androidx.core:core-ktx:1.13.1")
//
// If the app already has a FileProvider, don't add a second one (two with the same class clash): use its
// authority below instead of ".updates", and make sure its paths cover the cache's "update/" folder
// (Tether does this with ".files" and <cache-path name="cache" path="."/>).
package com.sezekai.sable

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app_updater").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "canInstall" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
                    )
                    "openInstallSettings" -> {
                        val i = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "install" -> {
                        val file = File(call.argument<String>("path")!!)
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
                        val i = Intent(Intent.ACTION_VIEW)
                        i.setDataAndType(uri, "application/vnd.android.package-archive")
                        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("update", e.message, null)
            }
        }
    }
}
