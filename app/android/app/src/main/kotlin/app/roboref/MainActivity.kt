package app.roboref

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EXTERNAL_BROWSER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "openInBrowser") {
                val url = call.argument<String>("url")
                result.success(openInExternalBrowser(url))
            } else {
                result.notImplemented()
            }
        }
    }

    private fun openInExternalBrowser(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        val uri = try {
            Uri.parse(url)
        } catch (_: Exception) {
            return false
        }
        val scheme = uri.scheme?.lowercase()
        if (scheme != "http" && scheme != "https") return false

        // Primary strategy: use an Intent selector targeting general browser handlers
        // so Android does not route our own App Link URL back into this app.
        val browserSelector = Intent(Intent.ACTION_VIEW).apply {
            addCategory(Intent.CATEGORY_BROWSABLE)
            data = Uri.fromParts("http", "", null)
        }
        val selectorIntent = Intent(Intent.ACTION_VIEW, uri).apply {
            addCategory(Intent.CATEGORY_BROWSABLE)
            selector = browserSelector
        }
        try {
            startActivity(selectorIntent)
            return true
        } catch (_: ActivityNotFoundException) {
            // Fall through to explicit package resolution.
        } catch (_: SecurityException) {
            // Fall through to explicit package resolution.
        }

        // Fallback strategy: resolve browser packages explicitly excluding this app.
        val probeIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")).apply {
            addCategory(Intent.CATEGORY_BROWSABLE)
        }
        val defaultResolve = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.resolveActivity(
                probeIntent,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.resolveActivity(probeIntent, PackageManager.MATCH_DEFAULT_ONLY)
        }
        val defaultPkg = defaultResolve?.activityInfo?.packageName
        if (!defaultPkg.isNullOrEmpty() && defaultPkg != "android" && defaultPkg != packageName) {
            val explicitIntent = Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                setPackage(defaultPkg)
            }
            try {
                startActivity(explicitIntent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Fall through to query all browser candidates.
            } catch (_: SecurityException) {
                // Fall through to query all browser candidates.
            }
        }

        val candidates = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(
                probeIntent,
                PackageManager.ResolveInfoFlags.of(0L),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(probeIntent, 0)
        }
        val browserPackages = candidates
            .mapNotNull { it.activityInfo?.packageName }
            .distinct()
            .filter { it != packageName && it != "android" }

        if (browserPackages.isEmpty()) return false

        val targetedIntents = browserPackages.map { pkg ->
            Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                setPackage(pkg)
            }
        }

        return try {
            if (targetedIntents.size == 1) {
                startActivity(targetedIntents.first())
            } else {
                val chooser = Intent.createChooser(targetedIntents.first(), null).apply {
                    putExtra(
                        Intent.EXTRA_INITIAL_INTENTS,
                        targetedIntents.drop(1).toTypedArray(),
                    )
                }
                startActivity(chooser)
            }
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    companion object {
        private const val EXTERNAL_BROWSER_CHANNEL = "app.roboref/external_browser"
    }
}
